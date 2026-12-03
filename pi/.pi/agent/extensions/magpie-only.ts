import type { ExtensionAPI } from "@earendil-works/pi-coding-agent";
import { builtinProviders } from "@earendil-works/pi-ai/providers/all";

export default function (pi: ExtensionAPI) {
  for (const { id, name } of builtinProviders()) {
    if (id === "magpie") continue;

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
}
