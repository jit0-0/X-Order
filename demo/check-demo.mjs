import { readFileSync } from "node:fs";
import assert from "node:assert/strict";

const html = readFileSync(new URL("./index.html", import.meta.url), "utf8");
const script = html.match(/<script>([\\s\\S]*?)<\\/script>/)?.[1];

assert.ok(script, "Demo page must contain an inline application script");
new Function(script);
for (const feature of ["Overview", "Orders", "Kitchen", "Menu", "QR Ordering", "Cashier", "Inventory", "Reports"]) {
  assert.ok(html.includes(feature), `Missing demo feature: ${feature}`);
}
for (const fn of ["submitGuestOrder", "advance", "markPaid", "saveItem", "saveState"]) {
  assert.ok(script.includes(`function ${fn}`), `Missing workflow function: ${fn}`);
}
console.log("X-Order owner demo checks passed: script syntax and core workflow entry points.");
