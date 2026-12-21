import { readFileSync } from "node:fs";
import assert from "node:assert/strict";
const config = JSON.parse(readFileSync(new URL("console.json", import.meta.url)));
assert(config.outboundRules.actions.every(({height}) => height > 0));
assert(new Set(config.shipmentQueue.columns).size === config.shipmentQueue.columns.length);
assert(config.exportSettings.every(({default: value}) => typeof value === "boolean"));
