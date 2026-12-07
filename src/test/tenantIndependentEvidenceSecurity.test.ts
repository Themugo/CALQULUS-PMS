import { readFileSync } from "node:fs";
import { resolve } from "node:path";

const source = readFileSync(
  resolve(process.cwd(), "src/features/tenant-portal/components/OrphanTenantHome.tsx"),
  "utf8",
);

describe("independent tenant private evidence handling", () => {
  it("stores private evidence object paths instead of public URLs", () => {
    expect(source).toContain("p_receipt_photo: path");
    expect(source).toContain("p_photo_url: path");
    expect(source).not.toContain("getPublicUrl(path)");
  });

  it("creates short-lived signed URLs before displaying private evidence", () => {
    expect(source).toContain("createSignedUrl(item.path, 1800)");
    expect(source).toContain('privateMediaUrls[`receipt:${p.id}`]');
    expect(source).toContain('privateMediaUrls[`condition:${ph.id}`]');
  });

  it("validates evidence images against the private bucket limits", () => {
    expect(source).toContain('["image/jpeg", "image/png", "image/webp", "image/heic"]');
    expect(source).toContain("5 * 1024 * 1024");
    expect(source).toContain("validateEvidenceImage(file)");
    expect(source).toContain("validateEvidenceImage(selectedPhotoFile)");
  });

  it("surfaces query errors rather than treating failed reads as empty records", () => {
    expect(source).toContain("if (error) throw error");
    expect(source).toContain("Some rental records could not be loaded");
  });
});
