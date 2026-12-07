import { readFileSync } from "node:fs";
import { describe, expect, it } from "vitest";
// @ts-expect-error deno module imported for pure-function testing
import { clientIpFromHeaders, isCallbackIpAllowed, parseAllowedIps } from "../../supabase/functions/_shared/callbackIp.ts";

const h = (ip?: string) => new Headers(ip ? { "x-forwarded-for": ip } : {});

describe("callback IP allow-list", () => {
  it("is off when unset or blank", () => {
    expect(isCallbackIpAllowed(h("1.2.3.4"), undefined)).toBe(true);
    expect(isCallbackIpAllowed(h(), " , ")).toBe(true);
  });
  it("allows only listed IPs (proxy-appended last forwarded hop)", () => {
    expect(parseAllowedIps("1.1.1.1, 2.2.2.2")).toEqual(["1.1.1.1", "2.2.2.2"]);
    expect(isCallbackIpAllowed(h("9.9.9.9, 2.2.2.2"), "1.1.1.1,2.2.2.2")).toBe(true);
    expect(isCallbackIpAllowed(h("3.3.3.3"), "1.1.1.1,2.2.2.2")).toBe(false);
    expect(isCallbackIpAllowed(h(), "1.1.1.1")).toBe(false);
  });
  it("cannot be bypassed by a client-forged first X-Forwarded-For hop", () => {
    // Attacker sends X-Forwarded-For: <allowed ip>; the proxy appends the real source.
    expect(isCallbackIpAllowed(h("2.2.2.2, 66.66.66.66"), "1.1.1.1,2.2.2.2")).toBe(false);
    expect(clientIpFromHeaders(h("2.2.2.2, 66.66.66.66"))).toBe("66.66.66.66");
  });
  it("prefers proxy-set cf-connecting-ip / x-real-ip over X-Forwarded-For", () => {
    expect(clientIpFromHeaders(new Headers({ "cf-connecting-ip": "5.5.5.5", "x-forwarded-for": "2.2.2.2" }))).toBe("5.5.5.5");
    expect(clientIpFromHeaders(new Headers({ "x-real-ip": "6.6.6.6", "x-forwarded-for": "2.2.2.2" }))).toBe("6.6.6.6");
  });
  it("is enforced before the secret check in mpesa-callback", () => {
    const s = readFileSync("supabase/functions/mpesa-callback/index.ts", "utf8");
    expect(s.indexOf("isCallbackIpAllowed(")).toBeGreaterThan(0);
    expect(s.indexOf("isCallbackIpAllowed(")).toBeLessThan(s.indexOf("Validate webhook secret"));
  });
});
