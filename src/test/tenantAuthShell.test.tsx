import { describe, expect, it } from "vitest";
import { render, screen } from "@testing-library/react";
import { MemoryRouter } from "react-router-dom";
import { QueryClient, QueryClientProvider } from "@tanstack/react-query";
import { TenantPortalShell, TENANT_ACCENT } from "@/features/auth/components/TenantPortalChrome";

function renderShell() {
  const queryClient = new QueryClient({ defaultOptions: { queries: { retry: false } } });
  return render(
    <QueryClientProvider client={queryClient}>
    <MemoryRouter>
      <TenantPortalShell>
        <form onSubmit={(e) => e.preventDefault()}>
          <button type="submit">Sign in</button>
        </form>
      </TenantPortalShell>
    </MemoryRouter>
    </QueryClientProvider>,
  );
}

describe("Tenant portal entry chrome", () => {
  it("renders the approved compact tenant headline and layout variant", () => {
    const { container } = renderShell();
    const headline = screen.getByRole("heading", { level: 1 });
    expect(headline).toHaveTextContent("Your home. Your records. In one place.");
    expect(headline.querySelectorAll("span.block").length).toBe(3);
    expect(container.querySelector('[data-login-layout="tenant"]')).not.toBeNull();
  });

  it("uses the tenant cyan accent and residential property-photo background", () => {
    const { container } = renderShell();
    const bgImage = container.querySelector('img[alt=""]');
    expect(bgImage).not.toBeNull();
    expect(bgImage?.getAttribute("src")).toMatch(/property-residential/);
    expect(TENANT_ACCENT).toBe("#0D9488");
  });

  it("carries the CALQULUS brand mark and portal description", () => {
    renderShell();
    expect(screen.getAllByText(/CALQULUS/i).length).toBeGreaterThan(0);
    expect(
      screen.getByText(/rent, payments, documents and service requests — securely connected to your tenancy/i),
    ).toBeInTheDocument();
  });

  it("renders the child sign-in form passed to it", () => {
    renderShell();
    expect(screen.getByRole("button", { name: /sign in/i })).toBeInTheDocument();
  });
});
