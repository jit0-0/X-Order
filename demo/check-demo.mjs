import { readFileSync } from "node:fs";
import assert from "node:assert/strict";

const html = readFileSync(new URL("./index.html", import.meta.url), "utf8");
const scriptStart = html.indexOf("<script>");
const scriptEnd = html.lastIndexOf("</script>");

assert.notEqual(scriptStart, -1, "Demo page must contain an inline application script");
assert.ok(scriptEnd > scriptStart, "Demo page must close its inline application script");

const script = html.slice(scriptStart + "<script>".length, scriptEnd);
new Function(script);

for (const feature of ["Overview", "Orders", "Kitchen", "Menu", "QR Ordering", "Cashier", "Inventory", "Reports"]) {
  assert.ok(html.includes(feature), `Missing demo feature: ${feature}`);
}

for (const fn of ["submitGuestOrder", "advance", "markPaid", "saveItem", "saveState"]) {
  assert.ok(script.includes(`function ${fn}`), `Missing workflow function: ${fn}`);
}

console.log("X-Order owner demo checks passed: script syntax and core workflow entry points.");
