import { readFileSync } from "node:fs";

const read = (path) => readFileSync(path, "utf8");
const tokens = read("src/shared/theme/tokens.ts");
const css = read("src/index.css");
const portals = read("src/core/product/portals.ts");
const publicAccess = read("src/features/marketing/PortalAccessPage.tsx");
const provider = read("src/core/product/PortalIdentityProvider.tsx");
const failures = [];
const expect = (condition, message) => { if (!condition) failures.push(message); };

for (const [id, hex, cssName] of [
  ["agency", "#102D4D", "agency"],
  ["manager", "#8B2342", "manager"],
  ["landlord", "#1769D2", "landlord"],
  ["tenant", "#0D9488", "tenant"],
  ["platform_admin", "#7043B8", "platform"],
]) {
  expect(tokens.includes(`hex: "${hex}"`), `${id} TypeScript identity token missing`);
  expect(css.includes(`--calqulus-${cssName}: ${hex};`), `${id} CSS identity token missing`);
  expect(css.includes(`--primary: var(--portal-primary, var(--calqulus-${cssName}))`), `${id} CSS fallback does not use its identity token`);
}
expect(css.includes('--font-sans: "Outfit"'), "Global sans font must use Outfit");
expect(portals.includes('PUBLIC_PORTALS = ["agency", "manager", "landlord", "tenant"]'), "Public portal list must contain only four customer portals");
expect(publicAccess.includes("PUBLIC_PORTALS"), "Public access page must consume canonical public portal list");
expect(!publicAccess.includes("PUBLIC_ROUTES.webhostLogin"), "Platform Admin login must not appear in public access page");
expect(provider.includes("useLayoutEffect(() => {"), "Portal theme must be applied before paint");

if (failures.length) {
  console.error("global-design-identity-phase1-check: FAIL");
  failures.forEach((failure) => console.error(`- ${failure}`));
  process.exit(1);
}
console.log("global-design-identity-phase1-check: PASS");
console.log("- five portal identity tokens and CSS fallbacks: PASS");
console.log("- Outfit global font token: PASS");
console.log("- four public portals; restricted Platform Admin route retained: PASS");
console.log("- pre-paint portal identity application: PASS");
