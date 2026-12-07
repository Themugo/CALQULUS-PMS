import React, { useEffect, useState } from "react";
import { Link, useNavigate } from "react-router-dom";
import {
  Activity, ArrowRight, BarChart3, ChevronDown, CircleDollarSign, Command,
  Eye, EyeOff, Grid3X3, Home, KeyRound, LockKeyhole, Mail, Shield, ShieldCheck, Users,
} from "lucide-react";
import { useAuth } from "@/features/auth/AuthContext";
import { Button } from "@/shared/components/ui/button";
import { Input } from "@/shared/components/ui/input";
import { Label } from "@/shared/components/ui/label";
import { useToast } from "@/shared/hooks/use-toast";
import { BackendStatusNotice } from "@/features/auth/components/BackendStatusNotice";
import { ensureSignedInRole, sanitizeAuthError } from "@/features/auth/lib/authFlow";
import { BrandMark } from "@/shared/components/branding/BrandMark";
import { AuthLoadingScreen } from "@/features/auth/components/AuthHeroChrome";
import { portalSurfaceProps } from "@/core/design";
import { PUBLIC_ROUTES } from "@/features/marketing/publicConfig";
import ForgotPasswordDialog from "@/features/auth/components/ForgotPasswordDialog";
import officeEstate from "@/assets/marketing/property-office.webp";

const capabilityTiles = [
  { icon: Command, label: "Platform", sub: "Control" },
  { icon: Users, label: "Users &", sub: "Access" },
  { icon: Activity, label: "Operations", sub: "& Health" },
  { icon: CircleDollarSign, label: "Subscriptions", sub: "& Billing" },
];

const trustItems = [
  { icon: ShieldCheck, label: "Restricted access" },
  { icon: Users, label: "Role-based control" },
  { icon: BarChart3, label: "Platform oversight" },
  { icon: Shield, label: "Audit & compliance" },
];

const WebhostAuth = () => {
  const navigate = useNavigate();
  const { user, signIn, signOut, loading, userRole } = useAuth();
  const { toast } = useToast();
  const [isSubmitting, setIsSubmitting] = useState(false);
  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const [showPassword, setShowPassword] = useState(false);

  useEffect(() => {
    if (!user || loading) return;
    if (userRole?.role === "webhost") {
      navigate("/webhost", { replace: true });
    } else if (userRole) {
      toast({ title: "Access denied", description: "This sign-in is for authorised platform administrators only.", variant: "destructive" });
      void signOut();
    }
  }, [user, loading, userRole, navigate, signOut, toast]);

  const handleLogin = async (event: React.FormEvent<HTMLFormElement>) => {
    event.preventDefault();
    if (isSubmitting) return;
    setIsSubmitting(true);
    const { error } = await signIn(email.trim(), password);
    if (error) {
      toast({ title: "Sign-in unsuccessful", description: sanitizeAuthError(error.message), variant: "destructive" });
      setIsSubmitting(false);
      return;
    }
    const roleCheck = await ensureSignedInRole(["webhost"]);
    if (!roleCheck.ok) {
      toast({ title: "Access denied", description: roleCheck.message, variant: "destructive" });
      await signOut();
      setIsSubmitting(false);
      return;
    }
    navigate("/webhost", { replace: true });
  };

  if (loading) return <AuthLoadingScreen />;

  return (
    <div
      {...portalSurfaceProps("platform_admin")}
      className="calq-admin-login min-h-screen overflow-x-hidden bg-[#100B24] text-slate-950"
    >
      <header className="relative z-20 flex min-h-[76px] items-center justify-between gap-4 border-b border-violet-100/70 bg-white px-4 py-3 shadow-[0_8px_30px_rgba(25,12,54,0.08)] sm:px-7 lg:px-10">
        <Link to={PUBLIC_ROUTES.home} aria-label="CALQULUS PMS home" className="flex min-w-0 items-center gap-3">
          <BrandMark size="md" forcePlatform />
          <span className="hidden min-w-0 sm:block">
            <span className="block font-heading text-[19px] font-extrabold leading-tight tracking-[-0.04em] text-[#171333]">CALQULUS<sup className="ml-0.5 text-[9px]">®</sup> PMS</span>
            <span className="block text-[10px] font-medium tracking-[-0.01em] text-slate-500">Property Operations & Financial Management System</span>
          </span>
        </Link>
        <div className="flex items-center gap-2 sm:gap-3">
          <span className="hidden rounded-full border border-violet-200 bg-violet-50 px-4 py-2 text-xs font-bold text-violet-800 sm:inline-flex">Platform Admin</span>
          <Link to={PUBLIC_ROUTES.portalAccess} className="inline-flex min-h-10 items-center gap-2 rounded-full px-3 text-xs font-semibold text-slate-700 transition hover:bg-violet-50 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-violet-500 sm:px-4 sm:text-sm">
            <Grid3X3 className="h-4 w-4" /> <span className="hidden sm:inline">Change portal</span><ChevronDown className="h-3.5 w-3.5" />
          </Link>
          <span className="hidden h-7 w-px bg-slate-200 sm:block" />
          <Link to={PUBLIC_ROUTES.home} className="inline-flex min-h-10 items-center gap-2 rounded-full px-3 text-xs font-semibold text-slate-700 transition hover:bg-violet-50 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-violet-500 sm:px-4 sm:text-sm">
            <Home className="h-4 w-4" /><span className="hidden sm:inline">Back to CALQULUS</span><span className="sm:hidden">Home</span>
          </Link>
        </div>
      </header>

      <main className="relative isolate min-h-[calc(100svh-76px)] overflow-hidden bg-[radial-gradient(ellipse_at_18%_18%,rgba(137,83,219,0.42),transparent_42%),linear-gradient(130deg,#100b24_0%,#211044_48%,#160c2e_100%)]">
        <div className="pointer-events-none absolute inset-0 opacity-[0.11]" style={{ backgroundImage: "linear-gradient(rgba(255,255,255,.12) 1px, transparent 1px),linear-gradient(90deg,rgba(255,255,255,.12) 1px,transparent 1px)", backgroundSize: "56px 56px" }} />
        <div className="relative mx-auto grid min-h-[calc(100svh-76px)] w-full max-w-[1600px] items-center gap-7 px-4 py-6 sm:px-7 sm:py-8 lg:grid-cols-[minmax(0,1fr)_minmax(390px,500px)] lg:gap-10 lg:px-10 xl:gap-16 xl:px-14">
          <section className="relative flex min-h-[330px] flex-col justify-center overflow-hidden rounded-[30px] border border-white/15 bg-[#211044] px-6 py-7 shadow-[0_28px_90px_rgba(0,0,0,.28)] sm:min-h-[410px] sm:px-9 sm:py-9 lg:min-h-[min(760px,calc(100svh-130px))] lg:px-11 lg:py-10">
            <img src={officeEstate} alt="Modern Nairobi commercial property and office estate" className="absolute inset-0 h-full w-full object-cover object-center opacity-55" />
            <div className="absolute inset-0 bg-[linear-gradient(105deg,rgba(18,10,43,.98)_0%,rgba(40,18,82,.88)_48%,rgba(45,20,82,.40)_100%)]" />
            <div className="absolute inset-0 bg-[radial-gradient(circle_at_78%_30%,rgba(190,144,255,.24),transparent_34%)]" />
            <div className="relative z-10 flex items-center gap-3">
              <BrandMark size="hero" forcePlatform />
              <div><p className="font-heading text-lg font-extrabold leading-none tracking-[-0.04em] text-white sm:text-xl">CALQULUS<sup className="text-[9px]">®</sup> PMS</p><p className="mt-1 text-[10px] font-medium text-violet-100/80">PROPERTY OPERATIONS & FINANCIAL MANAGEMENT SYSTEM</p></div>
            </div>
            <div className="relative z-10 mt-8 sm:mt-12">
              <div className="inline-flex items-center gap-2 rounded-full border border-violet-200/35 bg-violet-100/10 px-3.5 py-2 text-[11px] font-bold uppercase tracking-[0.16em] text-violet-100 backdrop-blur-md sm:text-xs"><ShieldCheck className="h-4 w-4" /> Platform Admin Portal</div>
              <h1 className="mt-5 max-w-[760px] font-heading text-[clamp(2.2rem,5.2vw,4.8rem)] font-extrabold leading-[0.98] tracking-[-0.055em] text-white">Platform Command Centre <span className="text-[#D8B9FF]">& Administration.</span></h1>
              <p className="mt-5 max-w-[650px] text-sm leading-6 text-violet-50/90 sm:text-base sm:leading-7">Operate, configure and oversee the entire CALQULUS PMS platform — securely, efficiently and at scale.</p>
            </div>
            <div className="relative z-10 mt-7 grid grid-cols-2 gap-2.5 sm:mt-9 sm:grid-cols-4 sm:gap-3">
              {capabilityTiles.map(({ icon: Icon, label, sub }) => <div key={label} className="flex min-h-[88px] flex-col justify-between rounded-2xl border border-violet-200/35 bg-[#1b1039]/55 p-3 text-white shadow-[0_12px_30px_rgba(0,0,0,.12)] backdrop-blur-md sm:min-h-[105px] sm:p-4"><Icon className="h-5 w-5 text-[#D8B9FF] sm:h-6 sm:w-6" /><span className="mt-3 text-xs font-semibold leading-tight sm:text-sm">{label}<br />{sub}</span></div>)}
            </div>
            <div className="relative z-10 mt-7 flex flex-wrap gap-x-4 gap-y-2 border-t border-white/20 pt-5 sm:mt-9 sm:gap-x-6">
              {trustItems.map(({ icon: Icon, label }) => <span key={label} className="inline-flex items-center gap-2 text-[10px] font-semibold text-violet-100/90 sm:text-xs"><Icon className="h-4 w-4 text-[#D8B9FF]" />{label}</span>)}
            </div>
          </section>

          <aside className="relative mx-auto w-full max-w-[500px] lg:py-4" aria-label="Platform administrator sign in">
            <div className="absolute -inset-5 rounded-[42px] bg-violet-400/20 blur-3xl" aria-hidden />
            <div className="relative rounded-[30px] border border-white/75 bg-white p-5 shadow-[0_32px_100px_rgba(0,0,0,.34)] sm:p-7 lg:p-8">
              <div className="mb-5 flex flex-col items-center text-center">
                <BrandMark size="hero" forcePlatform />
                <p className="mt-2 font-heading text-xl font-extrabold tracking-[-0.04em] text-[#191332] sm:text-2xl">CALQULUS<sup className="text-[9px]">®</sup> PMS</p>
                <p className="mt-1 text-[10px] text-slate-500">Property Operations & Financial Management System</p>
                <div className="mt-4 inline-flex items-center gap-2 rounded-full bg-[#F1E8FF] px-4 py-2 text-xs font-bold text-[#6333A5]"><ShieldCheck className="h-4 w-4" /> Platform Administration Portal</div>
                <h2 className="mt-5 font-heading text-3xl font-extrabold tracking-[-0.045em] text-[#171333] sm:text-[34px]">Welcome Back</h2>
                <p className="mt-1 text-sm leading-6 text-slate-600">Sign in to the CALQULUS platform command centre.</p>
              </div>

              <BackendStatusNotice />
              <form onSubmit={handleLogin} className="mt-5 space-y-4">
                <div className="space-y-1.5">
                  <Label htmlFor="platform-admin-email" className="text-sm font-semibold text-slate-700">Email address</Label>
                  <div className="relative"><Mail className="pointer-events-none absolute left-3.5 top-1/2 h-4 w-4 -translate-y-1/2 text-slate-400" /><Input id="platform-admin-email" type="email" autoComplete="username" inputMode="email" placeholder="admin@calqulus.site" value={email} onChange={(event) => setEmail(event.target.value)} required className="h-12 rounded-xl border-slate-200 bg-white pl-10 text-slate-900 placeholder:text-slate-400 focus-visible:border-violet-500 focus-visible:ring-violet-500/20" /></div>
                </div>
                <div className="space-y-1.5">
                  <Label htmlFor="platform-admin-password" className="text-sm font-semibold text-slate-700">Password</Label>
                  <div className="relative"><LockKeyhole className="pointer-events-none absolute left-3.5 top-1/2 h-4 w-4 -translate-y-1/2 text-slate-400" /><Input id="platform-admin-password" type={showPassword ? "text" : "password"} autoComplete="current-password" placeholder="Enter your password" value={password} onChange={(event) => setPassword(event.target.value)} required className="h-12 rounded-xl border-slate-200 bg-white pl-10 pr-12 text-slate-900 placeholder:text-slate-400 focus-visible:border-violet-500 focus-visible:ring-violet-500/20" /><button type="button" onClick={() => setShowPassword((value) => !value)} className="absolute right-1 top-1/2 inline-flex h-10 w-10 -translate-y-1/2 items-center justify-center rounded-lg text-slate-500 transition hover:bg-violet-50 hover:text-violet-800 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-violet-500" aria-label={showPassword ? "Hide password" : "Show password"} aria-pressed={showPassword}>{showPassword ? <EyeOff className="h-4 w-4" /> : <Eye className="h-4 w-4" />}</button></div>
                </div>
                <div className="flex items-center justify-end"><ForgotPasswordDialog variant="platform_admin" trigger={<button type="button" className="text-sm font-semibold text-[#713BC0] transition hover:text-[#4F238E] hover:underline">Forgot password?</button>} /></div>
                <Button type="submit" disabled={isSubmitting} className="h-12 w-full rounded-xl bg-gradient-to-r from-[#713BC0] to-[#54249D] text-sm font-bold text-white shadow-[0_10px_24px_rgba(91,42,164,.25)] transition hover:from-[#602EAA] hover:to-[#431B83] focus-visible:ring-2 focus-visible:ring-violet-500 focus-visible:ring-offset-2">
                  {isSubmitting ? <><span className="mr-2 inline-block h-4 w-4 animate-spin rounded-full border-2 border-white/40 border-t-white" />Signing in…</> : <><KeyRound className="mr-2 h-4 w-4" />Sign in to Platform Admin<ArrowRight className="ml-2 h-4 w-4" /></>}
                </Button>
              </form>

              <div className="mt-5 rounded-2xl border border-violet-200 bg-[#F7F1FF] p-4">
                <div className="flex items-start gap-3"><Shield className="mt-0.5 h-5 w-5 shrink-0 text-[#713BC0]" /><p className="text-xs leading-5 text-[#3D2B58]">Authorised platform administrators only. If you do not have admin access, contact your system administrator.</p></div>
              </div>
              <div className="mt-4 flex items-center justify-center gap-2 text-[11px] font-medium text-slate-500"><LockKeyhole className="h-3.5 w-3.5 text-[#713BC0]" /> Secure access <span className="text-slate-300">•</span> Role verified <span className="text-slate-300">•</span> Activity audited</div>
            </div>
            <p className="relative mt-4 text-center text-[11px] text-violet-100/65">© {new Date().getFullYear()} CALQULUS Limited · Platform administration workspace</p>
          </aside>
        </div>
      </main>
    </div>
  );
};

export default WebhostAuth;
