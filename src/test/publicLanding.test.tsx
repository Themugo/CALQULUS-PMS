import { afterEach, describe, expect, it, vi } from "vitest";
import { render, screen, within } from "@testing-library/react";
import { MemoryRouter } from "react-router-dom";
import { QueryClient, QueryClientProvider } from "@tanstack/react-query";
import { PublicLandingPage } from "@/features/marketing/PublicLandingPage";
import { PUBLIC_ROUTES } from "@/features/marketing/publicConfig";
import { DEFAULT_PUBLIC_SITE_CONFIG, mergePublicSiteConfig } from "@/features/marketing/publicSiteConfig";

// Public landing tests validate the canonical default contract, not whichever
// admin-managed configuration may be reachable in the test environment.
const mocks = vi.hoisted(() => ({ config: undefined as unknown }));
vi.mock("@/features/marketing/hooks/usePublicSiteConfig", () => ({
  usePublicSiteConfig: () => ({ data: mocks.config }),
}));

afterEach(() => { mocks.config = undefined; });

function renderAt(path: string) {
  const client = new QueryClient({
    defaultOptions: { queries: { retry: false } },
  });
  return render(
    <QueryClientProvider client={client}>
      <MemoryRouter initialEntries={[path]}>
        <PublicLandingPage />
      </MemoryRouter>
    </QueryClientProvider>,
  );
}

describe("PublicLandingPage", () => {
  it("renders the approved homepage headline as a single h1", () => {
    renderAt("/");
    const headings = screen.getAllByRole("heading", { level: 1 });
    expect(headings).toHaveLength(1);
    expect(headings[0]).toHaveTextContent(/every property/i);
    expect(headings[0]).toHaveTextContent(/every operation/i);
    expect(headings[0]).toHaveTextContent(/one connected system/i);
    expect(screen.queryByText(/ridgeview estate/i)).not.toBeInTheDocument();
    expect(screen.queryByText(/featured estate/i)).not.toBeInTheDocument();
  });

  it("shows a labelled product preview grounded in real workspace navigation", () => {
    renderAt("/");
    expect(screen.getByText("Operations overview")).toBeInTheDocument();
    expect(screen.getByText("Work queue")).toBeInTheDocument();
    expect(screen.getByText("Tenant workspace")).toBeInTheDocument();
    expect(screen.getByText("Illustrative product view — sample data")).toBeInTheDocument();
    expect(screen.queryByText("Portfolio activity")).not.toBeInTheDocument();
    expect(screen.queryByText("Estate overview")).not.toBeInTheDocument();
  });

  it("keeps the approved portal identities in the role icon only", () => {
    renderAt("/");
    const expected = [
      ["Agency sign in", "rgb(16, 45, 77)"],
      ["Property Manager sign in", "rgb(139, 35, 66)"],
      ["Landlord sign in", "rgb(23, 105, 210)"],
      ["Tenant sign in", "rgb(13, 148, 136)"],
    ] as const;
    for (const [name, color] of expected) {
      const card = screen.getByRole("link", { name });
      expect(card).toBeInTheDocument();
      expect(card.querySelector("span[style]")).toHaveStyle({ color });
      expect(card.querySelectorAll("h3")).toHaveLength(1);
    }
    expect(screen.queryByRole("link", { name: /platform admin sign in/i })).not.toBeInTheDocument();
  });

  it("renders admin-managed hero and portal imagery and descriptions", () => {
    const config = structuredClone(DEFAULT_PUBLIC_SITE_CONFIG);
    config.hero.slides[0].image = "https://cdn.example.test/ridgeview-hero.webp";
    config.hero.slides[0].mobileImage = "https://cdn.example.test/ridgeview-mobile.webp";
    config.hero.slides[0].imageAltText = "Managed estate aerial view";
    const agency = config.portals.find((item) => item.id === "agency")!;
    agency.image = "https://cdn.example.test/agency-estate.webp";
    agency.imageAltText = "Landscaped Nairobi estate managed by an agency";
    agency.description = "Manage landlord relationships, property portfolios and agency operations.";
    mocks.config = config;

    renderAt("/");

    expect(screen.getByAltText("Managed estate aerial view")).toHaveAttribute(
      "src",
      "https://cdn.example.test/ridgeview-hero.webp",
    );
    expect(screen.getByAltText("Landscaped Nairobi estate managed by an agency")).toHaveAttribute(
      "src",
      "https://cdn.example.test/agency-estate.webp",
    );
    expect(screen.getByText(agency.description)).toBeInTheDocument();
  });

  it("keeps all four public portals enabled and binds their canonical sign-in routes", () => {
    const config = structuredClone(DEFAULT_PUBLIC_SITE_CONFIG);
    config.portals = config.portals.filter((item) => item.id !== "tenant");
    config.portals[0].enabled = false;
    mocks.config = mergePublicSiteConfig(config);

    renderAt("/");

    expect(screen.getByRole("link", { name: /agency sign in/i })).toHaveAttribute("href", PUBLIC_ROUTES.agencyLogin);
    expect(screen.getByRole("link", { name: /property manager sign in/i })).toHaveAttribute("href", PUBLIC_ROUTES.managerSignIn);
    expect(screen.getByRole("link", { name: /landlord sign in/i })).toHaveAttribute("href", PUBLIC_ROUTES.landlordLogin);
    expect(screen.getByRole("link", { name: /tenant sign in/i })).toHaveAttribute("href", PUBLIC_ROUTES.tenantLogin);
  });

  it("keeps workspace routes available from the operations access desk", () => {
    renderAt("/");
    expect(screen.getByRole("link", { name: /agency sign in/i })).toHaveAttribute("href", PUBLIC_ROUTES.agencyLogin);
    expect(screen.getByRole("link", { name: /property manager sign in/i })).toHaveAttribute("href", PUBLIC_ROUTES.managerSignIn);
    expect(screen.getByRole("link", { name: /landlord sign in/i })).toHaveAttribute("href", PUBLIC_ROUTES.landlordLogin);
    expect(screen.getByRole("link", { name: /tenant sign in/i })).toHaveAttribute("href", PUBLIC_ROUTES.tenantLogin);
    const header = screen.getByRole("banner");
    expect(within(header).getByRole("link", { name: /request access/i })).toHaveAttribute(
      "href",
      PUBLIC_ROUTES.portalAccessSignUp,
    );
  });

  it("uses only working primary navigation in a compact order", () => {
    renderAt("/");
    const primary = screen.getByRole("navigation", { name: "Primary" });
    const labels = within(primary)
      .getAllByRole("link")
      .map((link) => link.textContent);
    expect(labels).toEqual(["Overview", "Workspaces", "Plans", "Support"]);
    expect(primary).not.toHaveTextContent("Solutions");
    expect(primary).not.toHaveTextContent("Resources");
    expect(primary).not.toHaveTextContent("Contact");
    const header = screen.getByRole("banner");
    expect(within(header).getByRole("link", { name: /sign in/i })).toHaveAttribute(
      "href",
      PUBLIC_ROUTES.portalAccessSignIn,
    );
  });

  it("marks the active navigation item for route and hash destinations", () => {
    renderAt("/#portals");
    const primary = screen.getByRole("navigation", { name: "Primary" });
    expect(within(primary).getByRole("link", { name: "Workspaces" })).toHaveAttribute("aria-current", "page");
    expect(within(primary).getByRole("link", { name: "Overview" })).not.toHaveAttribute("aria-current");
  });

  it("keeps the pricing route reachable and free of fabricated prices on the homepage", () => {
    renderAt("/");
    const planLinks = screen.getAllByRole("link", { name: /plans/i });
    expect(planLinks.some((link) => link.getAttribute("href") === PUBLIC_ROUTES.pricing)).toBe(true);
    expect(screen.queryByText(/\/ property \/ month/i)).not.toBeInTheDocument();
  });

  it("renders the pricing page without duplicating the homepage h1", () => {
    renderAt("/pricing");
    expect(screen.getByRole("heading", { level: 1 })).toHaveTextContent(
      "Simple pricing for property operations.",
    );
    expect(screen.getAllByText(/\/ property \/ month/i).length).toBeGreaterThan(0);
  });

  it("renders the core operations index with one footer and no trust band", () => {
    renderAt("/");
    expect(screen.getByRole("heading", { name: /everything behind a well-managed property/i })).toBeInTheDocument();
    for (const title of [
      /properties & units/i,
      /tenants & leases/i,
      /billing & payments/i,
      /maintenance & service/i,
      /payouts & approvals/i,
      /reports & audit trail/i,
    ]) {
      expect(screen.getByRole("heading", { name: title })).toBeInTheDocument();
    }
    expect(screen.getByText(/agency and landlord accounts are created by invitation/i)).toBeInTheDocument();
    expect(screen.getAllByRole("contentinfo")).toHaveLength(1);
    expect(screen.queryByText(/role-based access/i)).not.toBeInTheDocument();
    expect(screen.queryByText(/built to scale/i)).not.toBeInTheDocument();
    expect(screen.queryByRole("heading", { name: /browse published listings/i })).not.toBeInTheDocument();
    expect(screen.queryByRole("heading", { name: /property search/i })).not.toBeInTheDocument();
    expect(screen.queryByText(/all systems operational/i)).not.toBeInTheDocument();
    expect(screen.queryByRole("link", { name: /find a property|browse listings|property directory/i })).not.toBeInTheDocument();
    expect(screen.queryByText(/\d+ active tenants/i)).not.toBeInTheDocument();
  });

  it("does not render promotional carousel, testimonial or newsletter signup", () => {
    const { container } = renderAt("/");
    expect(container.querySelector('[aria-roledescription="carousel"]')).toBeNull();
    expect(container.querySelector('form input[type="email"]')).toBeNull();
    expect(screen.queryByText(/ready to run your portfolio/i)).not.toBeInTheDocument();
  });

  it("keeps the pricing page reachable", () => {
    renderAt("/pricing");
    expect(screen.getByRole("heading", { level: 1 })).toHaveTextContent("Simple pricing for property operations.");
    expect(screen.getAllByText(/\/ property \/ month/i).length).toBeGreaterThan(0);
  });

  it("does not fabricate certifications or fake social links", () => {
    renderAt("/");
    expect(screen.queryByText(/SOC ?2/i)).not.toBeInTheDocument();
    expect(screen.queryByText(/ISO ?\d{4,5}/i)).not.toBeInTheDocument();
    expect(screen.queryByText(/PCI/i)).not.toBeInTheDocument();
    expect(screen.queryByRole("link", { name: /linkedin|facebook|instagram/i })).not.toBeInTheDocument();
  });
});
