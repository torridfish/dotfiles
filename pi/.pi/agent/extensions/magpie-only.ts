import { readFile } from "node:fs/promises";
import { join } from "node:path";
import type { Model, Provider, ThinkingLevelMap } from "@earendil-works/pi-ai";
import { isModelType } from "@earendil-works/pi-ai";
import { stream, streamSimple } from "@earendil-works/pi-ai/compat";
import { builtinProviders } from "@earendil-works/pi-ai/providers/all";
import { getAgentDir, type ExtensionAPI } from "@earendil-works/pi-coding-agent";

const MAGPIE_PROVIDER_ID = "magpie";
const DEFAULT_CONTEXT_WINDOW = 128000;
const DEFAULT_MAX_TOKENS = 16384;
const COLD_START_TIMEOUT_MS = 5000;

interface MagpiePricing {
  prompt?: string | number;
  completion?: string | number;
  input_cache_read?: string | number;
  input_cache_write?: string | number;
}

interface MagpieModelEntry {
  id?: string;
  display_name?: string;
  owned_by?: string;
  context_window?: number;
  context_length?: number;
  max_input_tokens?: number;
  max_output_tokens?: number;
  modalities?: {
    input?: string[];
    output?: string[];
  };
  reasoning?: boolean;
  reasoning_levels?: string[];
  pricing?: MagpiePricing;
}

function normalizeBaseUrl(url: string): string {
  return url.replace(/\/+$/u, "");
}

function positiveFiniteNumber(...candidates: Array<number | undefined>): number | undefined {
  for (const value of candidates) {
    if (typeof value === "number" && Number.isFinite(value) && value > 0) {
      return value;
    }
  }
  return undefined;
}

function parsePricePerMillion(value: string | number | undefined): number {
  if (value === undefined) return 0;
  const parsed = typeof value === "number" ? value : Number(value);
  if (!Number.isFinite(parsed) || parsed <= 0) return 0;
  return Number((parsed * 1_000_000).toPrecision(12));
}

function buildDisplayName(entry: MagpieModelEntry, id: string): string {
  const baseName = entry.display_name?.trim() || id;
  const isRoutingGroup = id.startsWith("group/") || id.startsWith("auto/");
  const suffix = isRoutingGroup ? "routing group" : entry.owned_by?.trim();
  return suffix ? `${baseName} \u00b7 ${suffix}` : baseName;
}

function buildThinkingLevelMap(
  reasoning: boolean,
  reasoningLevels: string[] | undefined,
): ThinkingLevelMap | undefined {
  if (!reasoning || !Array.isArray(reasoningLevels) || reasoningLevels.length === 0) {
    return undefined;
  }

  const levels = new Set(reasoningLevels.map((level) => level.toLowerCase()));
  const hasUltra = levels.has("ultra");

  return {
    off: levels.has("none") ? "none" : null,
    minimal: levels.has("minimal") ? "minimal" : null,
    low: levels.has("low") ? "low" : null,
    medium: levels.has("medium") ? "medium" : null,
    high: levels.has("high") ? "high" : null,
    xhigh: hasUltra
      ? levels.has("max")
        ? "max"
        : levels.has("xhigh")
          ? "xhigh"
          : null
      : levels.has("xhigh")
        ? "xhigh"
        : null,
    max: hasUltra ? "ultra" : levels.has("max") ? "max" : null,
  };
}

function toPiModel(entry: MagpieModelEntry, baseUrl: string): Model<"openai-completions"> | undefined {
  const id = entry.id?.trim();
  if (!id) return undefined;

  const reasoning = entry.reasoning === true;
  const thinkingLevelMap = buildThinkingLevelMap(reasoning, entry.reasoning_levels);
  const inputModalities = entry.modalities?.input ?? [];
  const input: ("text" | "image")[] = inputModalities.includes("image") ? ["text", "image"] : ["text"];

  return {
    id,
    name: buildDisplayName(entry, id),
    api: "openai-completions",
    provider: MAGPIE_PROVIDER_ID,
    baseUrl,
    reasoning,
    ...(thinkingLevelMap ? { thinkingLevelMap } : {}),
    input,
    cost: {
      input: parsePricePerMillion(entry.pricing?.prompt),
      output: parsePricePerMillion(entry.pricing?.completion),
      cacheRead: parsePricePerMillion(entry.pricing?.input_cache_read),
      cacheWrite: parsePricePerMillion(entry.pricing?.input_cache_write),
    },
    contextWindow:
      positiveFiniteNumber(entry.context_window, entry.context_length, entry.max_input_tokens) ??
      DEFAULT_CONTEXT_WINDOW,
    maxTokens: positiveFiniteNumber(entry.max_output_tokens) ?? DEFAULT_MAX_TOKENS,
  };
}

async function fetchMagpieModels(
  baseUrl: string,
  apiKey: string | undefined,
  signal: AbortSignal,
): Promise<Model<"openai-completions">[]> {
  const normalizedBaseUrl = normalizeBaseUrl(baseUrl);
  const headers: Record<string, string> = { Accept: "application/json" };
  if (apiKey) {
    headers.Authorization = `Bearer ${apiKey}`;
  }

  const response = await fetch(`${normalizedBaseUrl}/models`, { headers, signal });
  if (!response.ok) {
    throw new Error(`Magpie /models request failed with status ${response.status}`);
  }

  const payload = (await response.json()) as { data?: unknown };
  if (!Array.isArray(payload.data)) {
    throw new Error("Invalid Magpie /models response: missing data array");
  }

  const models: Model<"openai-completions">[] = [];
  for (const item of payload.data) {
    if (typeof item !== "object" || item === null) continue;
    const model = toPiModel(item as MagpieModelEntry, normalizedBaseUrl);
    if (model) models.push(model);
  }
  return models;
}

function resolveSimpleConfigValue(raw: string | undefined): string | undefined {
  if (!raw) return undefined;
  const envMatch = /^\$(?:\{([A-Za-z_][A-Za-z0-9_]*)\}|([A-Za-z_][A-Za-z0-9_]*))$/u.exec(raw.trim());
  if (envMatch) {
    return process.env[envMatch[1] ?? envMatch[2]];
  }
  if (raw.startsWith("!")) return undefined;
  return raw;
}

async function hasCachedMagpieModels(agentDir: string): Promise<boolean> {
  try {
    const raw = await readFile(join(agentDir, "models-store.json"), "utf-8");
    const parsed = JSON.parse(raw) as Record<string, { models?: unknown[] } | undefined>;
    const cached = parsed[MAGPIE_PROVIDER_ID]?.models;
    return Array.isArray(cached) && cached.length > 0;
  } catch {
    return false;
  }
}

async function readMagpieConfigFromModelsJson(
  agentDir: string,
): Promise<{ baseUrl?: string; apiKey?: string }> {
  try {
    const raw = await readFile(join(agentDir, "models.json"), "utf-8");
    const parsed = JSON.parse(raw) as {
      providers?: Record<string, { baseUrl?: string; apiKey?: string } | undefined>;
    };
    const magpie = parsed.providers?.[MAGPIE_PROVIDER_ID];
    return {
      baseUrl: magpie?.baseUrl,
      apiKey: resolveSimpleConfigValue(magpie?.apiKey),
    };
  } catch {
    return {};
  }
}

export default async function (pi: ExtensionAPI) {
  for (const { id, name } of builtinProviders()) {
    if (id === MAGPIE_PROVIDER_ID) continue;

    const streamDisabled = (): never => {
      throw new Error(`Provider ${id} is disabled by the Magpie-only extension.`);
    };

    pi.registerProvider({
      id,
      name,
      auth: {},
      getModels: () => [],
      stream: streamDisabled,
      streamSimple: streamDisabled,
    });
  }

  let models: Model<"openai-completions">[] = [];
  let coldStartFetchedAt: number | undefined;

  if (process.env.PI_OFFLINE === undefined) {
    const agentDir = getAgentDir();
    if (!(await hasCachedMagpieModels(agentDir))) {
      const { baseUrl, apiKey } = await readMagpieConfigFromModelsJson(agentDir);
      if (baseUrl) {
        try {
          const fetched = await fetchMagpieModels(
            baseUrl,
            apiKey,
            AbortSignal.timeout(COLD_START_TIMEOUT_MS),
          );
          if (fetched.length > 0) {
            models = fetched;
            coldStartFetchedAt = Date.now();
          }
        } catch {
          // Allow startup to continue when the gateway is temporarily unreachable.
        }
      }
    }
  }

  const magpieProvider: Provider<"openai-completions"> = {
    id: MAGPIE_PROVIDER_ID,
    name: "Magpie",
    auth: {},
    getModels: () => models,
    refreshModels: async (context) => {
      if (context.stored) {
        const restored = context.stored.models.filter(
          (model): model is Model<"openai-completions"> =>
            model.provider === MAGPIE_PROVIDER_ID &&
            isModelType(model, "chat") &&
            model.api === "openai-completions",
        );
        if (restored.length > 0) {
          if (
            !(await context.publish({
              update: () => {
                models = restored;
              },
            }))
          ) {
            return;
          }
        }
      } else if (coldStartFetchedAt !== undefined && models.length > 0) {
        const checkedAt = coldStartFetchedAt;
        if (
          await context.publish({
            persist: { models, checkedAt },
          })
        ) {
          coldStartFetchedAt = undefined;
        }
      }

      if (!context.allowNetwork || context.signal.aborted) return;

      const baseUrl = context.baseUrl;
      if (!baseUrl) return;

      const apiKey = context.credential?.type === "api_key" ? context.credential.key : undefined;
      const refreshed = await fetchMagpieModels(baseUrl, apiKey, context.signal);
      if (context.signal.aborted || refreshed.length === 0) return;

      await context.publish({
        persist: { models: refreshed, checkedAt: Date.now() },
        update: () => {
          models = refreshed;
          coldStartFetchedAt = undefined;
        },
      });
    },
    stream: (model, context, options) => stream(model, context, options),
    streamSimple: (model, context, options) => streamSimple(model, context, options),
  };

  pi.registerProvider(magpieProvider);
}
