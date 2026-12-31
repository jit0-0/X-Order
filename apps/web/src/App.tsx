import { useEffect, useMemo, useState } from "react";
import type { FormEvent } from "react";
import type { Session } from "@supabase/supabase-js";
import { ArrowUpRight, Check, ChevronDown, CircleAlert, CreditCard, Globe2, LoaderCircle, LogOut, ShieldCheck, Store, UtensilsCrossed } from "lucide-react";
import { isSupabaseConfigured, supabase } from "./lib/supabase";
import "./styles.css";

type Restaurant = { id: string; name: string; country_code: string; currency_code: string };
type Provider = { provider_code: string; country_code: string; display_name: string; currency_codes: string[]; payment_rails: string[]; recurring_mode: string; availability_note: string; is_enabled: boolean };
type PaymentMethod = { provider_code: string; enabled: boolean; onboarding_status: string; display_label: string };
type MembershipRow = { restaurant_id: string; role: string; status: string; restaurants: Restaurant | Restaurant[] | null };

const countryNames: Record<string, string> = { NP: "Nepal", IN: "India", PK: "Pakistan" };
const currencyNames: Record<string, string> = { NPR: "Nepalese rupee", INR: "Indian rupee", PKR: "Pakistani rupee" };

export default function App() {
  const [session, setSession] = useState<Session | null>(null);
  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const [busy, setBusy] = useState(false);
  const [message, setMessage] = useState("");
  const [restaurants, setRestaurants] = useState<Restaurant[]>([]);
  const [restaurantId, setRestaurantId] = useState("");
  const [providers, setProviders] = useState<Provider[]>([]);
  const [methods, setMethods] = useState<PaymentMethod[]>([]);
  const [subscriptionProvider, setSubscriptionProvider] = useState("");
  const [loadingSettings, setLoadingSettings] = useState(false);

  useEffect(() => {
    if (!supabase) return;
    supabase.auth.getSession().then(({ data }) => setSession(data.session));
    const { data } = supabase.auth.onAuthStateChange((_event, next) => setSession(next));
    return () => data.subscription.unsubscribe();
  }, []);

  useEffect(() => {
    if (!supabase || !session) { setRestaurants([]); return; }
    let active = true;
    (async () => {
      const { data, error } = await supabase.from("restaurant_memberships")
        .select("restaurant_id,role,status,restaurants(id,name,country_code,currency_code)")
        .eq("user_id", session.user.id).eq("status", "active");
      if (!active) return;
      if (error) { setMessage(error.message); return; }
      const rows = (data ?? []) as unknown as MembershipRow[];
      const owned = rows.filter((row) => row.role === "owner" && row.restaurants).map((row) => Array.isArray(row.restaurants) ? row.restaurants[0] : row.restaurants).filter((value): value is Restaurant => Boolean(value));
      setRestaurants(owned);
      if (owned.length && !owned.some((r) => r.id === restaurantId)) setRestaurantId(owned[0].id);
    })();
    return () => { active = false; };
  }, [session, restaurantId]);

  useEffect(() => {
    if (!supabase || !restaurantId) return;
    let active = true;
    setLoadingSettings(true);
    (async () => {
      const restaurant = restaurants.find((r) => r.id === restaurantId);
      if (!restaurant) return;
      const [catalog, enabled, billing] = await Promise.all([
        supabase!.from("payment_provider_catalog").select("provider_code,country_code,display_name,currency_codes,payment_rails,recurring_mode,availability_note,is_enabled").eq("country_code", restaurant.country_code),
        supabase!.from("restaurant_payment_methods").select("provider_code,enabled,onboarding_status,display_label").eq("restaurant_id", restaurantId),
        supabase!.from("restaurant_billing_preferences").select("preferred_provider_code").eq("restaurant_id", restaurantId).maybeSingle(),
      ]);
      if (!active) return;
      if (catalog.error || enabled.error || billing.error) setMessage(catalog.error?.message ?? enabled.error?.message ?? billing.error?.message ?? "Could not load payment settings.");
      setProviders(catalog.data ?? []);
      setMethods(enabled.data ?? []);
      setSubscriptionProvider(billing.data?.preferred_provider_code ?? "");
      setLoadingSettings(false);
    })();
    return () => { active = false; };
  }, [restaurantId, restaurants]);

  const restaurant = restaurants.find((r) => r.id === restaurantId);
  const methodMap = useMemo(() => new Map(methods.map((m) => [m.provider_code, m])), [methods]);

  async function signIn(event: FormEvent) {
    event.preventDefault();
    if (!supabase) return;
    setBusy(true); setMessage("");
    const { error } = await supabase.auth.signInWithPassword({ email, password });
    setMessage(error ? error.message : "Signed in.");
    setBusy(false);
  }
  async function signOut() { await supabase?.auth.signOut(); setSession(null); setRestaurants([]); }
  async function toggleProvider(provider: Provider, enabled: boolean) {
    if (!supabase || !restaurant) return;
    setBusy(true); setMessage("");
    const current = methodMap.get(provider.provider_code);
    const next = { restaurant_id: restaurant.id, provider_code: provider.provider_code, enabled, display_label: current?.display_label ?? provider.display_name };
    const { error } = await supabase.from("restaurant_payment_methods").upsert(next, { onConflict: "restaurant_id,provider_code" });
    if (error) setMessage(error.message);
    else setMethods((old) => [...old.filter((m) => m.provider_code !== provider.provider_code), { ...next, onboarding_status: current?.onboarding_status ?? "not_started" }]);
    setBusy(false);
  }
  async function saveSubscriptionProvider() {
    if (!supabase || !restaurant) return;
    setBusy(true); setMessage("");
    const { error } = await supabase.from("restaurant_billing_preferences").upsert({ restaurant_id: restaurant.id, preferred_provider_code: subscriptionProvider || null }, { onConflict: "restaurant_id" });
    setMessage(error ? error.message : "Subscription payment preference saved.");
    setBusy(false);
  }

  if (!isSupabaseConfigured || !supabase) return <main className="auth-shell"><section className="auth-card"><Brand /><h1>Connect your workspace</h1><p>Set VITE_SUPABASE_URL and VITE_SUPABASE_PUBLISHABLE_KEY to enable secure sign-in.</p></section></main>;
  if (!session) return <main className="auth-shell"><section className="auth-card"><Brand /><span className="eyebrow">RESTAURANT OWNER PORTAL</span><h1>Welcome back.</h1><p>Sign in to configure customer payments and your X-Order subscription payment preference.</p><form onSubmit={signIn}><label>Email address<input type="email" autoComplete="email" required value={email} onChange={(e) => setEmail(e.target.value)} /></label><label>Password<input type="password" autoComplete="current-password" required value={password} onChange={(e) => setPassword(e.target.value)} /></label><button className="primary-action" disabled={busy}>{busy ? "Signing in…" : "Sign in"} <ArrowUpRight size={16}/></button></form>{message && <p className="notice">{message}</p>}</section></main>;

  return <main className="dashboard-shell">
    <header className="dashboard-topbar"><Brand /><div className="account"><span>{session.user.email}</span><button className="quiet-button" onClick={signOut}><LogOut size={15}/> Sign out</button></div></header>
    <div className="dashboard-layout"><aside className="sidebar"><span className="eyebrow">WORKSPACE</span><a className="nav-active" href="#payments"><CreditCard size={17}/> Payments</a><a href="#subscription"><ShieldCheck size={17}/> Subscription billing</a><div className="sidebar-note"><ShieldCheck size={18}/><span>Payment status is verified server-side. Never share gateway secrets in this dashboard.</span></div></aside>
      <section className="dashboard-content">
        <div className="page-heading"><div><span className="eyebrow">SETTINGS / PAYMENTS</span><h1>Payment settings</h1><p>Choose how customers pay your restaurant and how you pay for X-Order.</p></div><span className="secure-pill"><ShieldCheck size={14}/> Secure workspace</span></div>
        {restaurants.length === 0 ? <div className="empty-state"><Store size={25}/><h2>No owner workspace found</h2><p>This account needs an active owner membership. Ask an existing restaurant owner to invite it.</p></div> : <>
          <div className="restaurant-picker"><label htmlFor="restaurant-select">Restaurant workspace</label><div><Store size={17}/><select id="restaurant-select" value={restaurantId} onChange={(e) => setRestaurantId(e.target.value)}>{restaurants.map((r) => <option key={r.id} value={r.id}>{r.name}</option>)}</select><ChevronDown size={16}/></div>{restaurant && <small><Globe2 size={13}/> {countryNames[restaurant.country_code] ?? restaurant.country_code} · {restaurant.currency_code} ({currencyNames[restaurant.currency_code] ?? "local currency"})</small>}</div>
          {loadingSettings ? <div className="loading"><LoaderCircle className="spin"/> Loading payment settings…</div> : <>
            <section id="payments" className="settings-section"><div className="settings-title"><div><span className="eyebrow">CUSTOMER CHECKOUT</span><h2>Restaurant payment methods</h2></div><span className="count-pill">{providers.length} available</span></div><p className="section-copy">Enable approved payment methods that customers can use for food orders. Only providers enabled by X-Order for your country are listed.</p>
              {providers.length === 0 ? <div className="notice-panel"><CircleAlert size={18}/><div><b>No gateways are enabled for this market yet.</b><span>Provider onboarding and platform approval are required before a payment method can be switched on.</span></div></div> : providers.map((provider) => { const current = methodMap.get(provider.provider_code); const checked = Boolean(current?.enabled); const connected = current?.onboarding_status === "connected"; return <article className="provider-row" key={provider.provider_code}><div className="provider-logo"><CreditCard size={20}/></div><div className="provider-info"><b>{provider.display_name}</b><span>{provider.payment_rails.join(" · ")} · {provider.currency_codes.join(", ")}</span><small>{provider.is_enabled ? provider.availability_note : "Not yet enabled by X-Order. Merchant onboarding and platform approval are pending."}</small><small className="provider-status">{connected ? "Merchant account connected" : "Merchant connection required"} · {provider.is_enabled ? "Platform candidate" : "Awaiting platform activation"}</small></div><label className="switch"><input type="checkbox" checked={checked} disabled={busy || !connected || !provider.is_enabled} onChange={(e) => toggleProvider(provider, e.target.checked)}/><span/></label></article>; })}
            </section>
            <section id="subscription" className="settings-section"><div className="settings-title"><div><span className="eyebrow">X-ORDER BILLING</span><h2>Subscription payment preference</h2></div></div><p className="section-copy">This is separate from the payment methods your diners use. Choose a preferred available provider for invoices and renewal checkout.</p><div className="billing-choice"><label htmlFor="billing-provider">Preferred provider</label><select id="billing-provider" value={subscriptionProvider} onChange={(e) => setSubscriptionProvider(e.target.value)}><option value="">No preference / choose at checkout</option>{providers.filter((p) => p.is_enabled && methodMap.get(p.provider_code)?.enabled && methodMap.get(p.provider_code)?.onboarding_status === "connected").map((p) => <option key={p.provider_code} value={p.provider_code}>{p.display_name}</option>)}</select><button className="primary-action" disabled={busy} onClick={saveSubscriptionProvider}>{busy ? "Saving…" : "Save preference"} <Check size={16}/></button></div><p className="fine-print">Renewal behavior depends on the provider's approved capabilities. Until a mandate is verified, renewal requires customer approval.</p></section>
          </>}
          {message && <p className="notice" role="status">{message}</p>}
        </>}
      </section>
    </div>
  </main>;
}

function Brand() { return <a className="brand" href="/" aria-label="X-Order"><span className="brand-mark"><UtensilsCrossed size={18}/></span><span>X-ORDER</span></a>; }
