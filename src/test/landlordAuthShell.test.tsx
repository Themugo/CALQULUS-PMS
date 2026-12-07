import { describe, expect, it } from "vitest";
import { render, screen } from "@testing-library/react";
import { MemoryRouter } from "react-router-dom";
import { QueryClient, QueryClientProvider } from "@tanstack/react-query";
import { LandlordPortalShell, LANDLORD_ACCENT } from "@/features/auth/components/LandlordPortalChrome";

function renderShell() {
  const queryClient = new QueryClient({ defaultOptions: { queries: { retry: false } } });
  return render(
    <QueryClientProvider client={queryClient}>
      <MemoryRouter>
        <LandlordPortalShell>
          <form onSubmit={(e) => e.preventDefault()}>
            <button type="submit">Sign in</button>
          </form>
        </LandlordPortalShell>
      </MemoryRouter>
    </QueryClientProvider>,
  );
}

describe("Landlord portal entry chrome", () => {
  it("renders the approved owner-focused headline", () => {
    renderShell();
    const headline = screen.getByRole("heading", { level: 1 });
    expect(headline).toHaveTextContent(/your property/i);
    expect(headline).toHaveTextContent(/your returns/i);
    expect(headline).toHaveTextContent(/clear visibility/i);
    expect(headline.querySelectorAll("span.block").length).toBe(3);
  });

  it("uses the landlord premium-blue accent and property-photo background", () => {
    const { container } = renderShell();
    const bgImage = container.querySelector('img[alt=""]');
    expect(bgImage).not.toBeNull();
    expect(bgImage?.getAttribute("src")).toMatch(/property-residential/);
    expect(LANDLORD_ACCENT).toBe("#1769D2");
  });

  it("carries the CALQULUS brand mark and portal description", () => {
    const { container } = renderShell();
    expect(screen.getAllByText(/CALQULUS/i).length).toBeGreaterThan(0);
    expect(screen.getByText(/see how your properties are performing/i)).toBeInTheDocument();
    expect(screen.getByText("Portfolio")).toBeInTheDocument();
    expect(screen.getByText("Income")).toBeInTheDocument();
    expect(screen.getByText("Statements")).toBeInTheDocument();
    expect(container.querySelector('[data-login-layout="landlord"]')).not.toBeNull();
  });

  it("renders the child sign-in form passed to it", () => {
    renderShell();
    expect(screen.getByRole("button", { name: /sign in/i })).toBeInTheDocument();
  });
});
