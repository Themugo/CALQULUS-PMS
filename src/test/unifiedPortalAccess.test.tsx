import { describe, expect, it, vi } from "vitest";
import { render, screen } from "@testing-library/react";
import { MemoryRouter } from "react-router-dom";
import { QueryClient, QueryClientProvider } from "@tanstack/react-query";
import PortalAccessPage from "@/features/marketing/PortalAccessPage";
import { PUBLIC_ROUTES } from "@/features/marketing/publicConfig";

vi.mock("@/features/marketing/hooks/usePublicSiteConfig", () => ({
  usePublicSiteConfig: () => ({ data: undefined }),
}));
vi.mock("@/core/product/PortalIdentityProvider", () => ({
  usePortalIdentity: () => ({ identities: {
    agency: { primaryHex: "#102D4D", backgroundImageUrl: "" },
    manager: { primaryHex: "#8B2342", backgroundImageUrl: "" },
    landlord: { primaryHex: "#1769D2", backgroundImageUrl: "" },
    tenant: { primaryHex: "#0D9488", backgroundImageUrl: "" },
    platform_admin: { primaryHex: "#7043B8", backgroundImageUrl: "" },
  } }),
}));

function renderAccess() {
  const client = new QueryClient({ defaultOptions: { queries: { retry: false } } });
  return render(<QueryClientProvider client={client}><MemoryRouter initialEntries={["/portal-access"]}><PortalAccessPage /></MemoryRouter></QueryClientProvider>);
}

describe("Unified portal access", () => {
  it("shows all five dedicated workspaces with their existing login destinations", () => {
    renderAccess();
    expect(screen.getByRole("heading", { name: /one platform\. five dedicated workspaces/i })).toBeInTheDocument();
    expect(screen.getByRole("link", { name: /enter agency/i })).toHaveAttribute("href", PUBLIC_ROUTES.agencyLogin);
    expect(screen.getByRole("link", { name: /enter manager desk/i })).toHaveAttribute("href", PUBLIC_ROUTES.managerSignIn);
    expect(screen.getByRole("link", { name: /enter landlord view/i })).toHaveAttribute("href", PUBLIC_ROUTES.landlordLogin);
    expect(screen.getByRole("link", { name: /enter tenant portal/i })).toHaveAttribute("href", PUBLIC_ROUTES.tenantLogin);
    expect(screen.getByRole("link", { name: /enter platform admin/i })).toHaveAttribute("href", PUBLIC_ROUTES.webhostLogin);
  });
});
