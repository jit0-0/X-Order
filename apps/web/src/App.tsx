import { ArrowUpRight, ChefHat, ClipboardList, CreditCard, LayoutDashboard, QrCode, ShieldCheck, Store, UtensilsCrossed } from "lucide-react";

const modules = [
  { icon: QrCode, title: "QR ordering", detail: "Digital menus and customer ordering" },
  { icon: ClipboardList, title: "Order management", detail: "Track dine-in, pickup and delivery" },
  { icon: ChefHat, title: "Kitchen workspace", detail: "A focused preparation queue" },
  { icon: Store, title: "Restaurant workspace", detail: "Menus, tables and staff operations" },
  { icon: CreditCard, title: "Subscriptions", detail: "Plans, billing and feature entitlements" },
  { icon: ShieldCheck, title: "Tenant security", detail: "Restaurant-scoped access controls" },
];

export default function App() {
  return (
    <main className="shell">
      <header className="topbar">
        <a className="brand" href="/" aria-label="X-Order home">
          <span className="brand-mark"><UtensilsCrossed size={19} /></span>
          <span>X-ORDER</span>
        </a>
        <span className="environment">PRODUCT FOUNDATION · v0.1</span>
      </header>

      <section className="hero">
        <div className="hero-copy">
          <span className="eyebrow"><LayoutDashboard size={14} /> RESTAURANT OPERATIONS PLATFORM</span>
          <h1>Run your restaurant.<br /><em>On one platform.</em></h1>
          <p className="intro">Digital ordering, kitchen operations and restaurant management, designed to work together.</p>
          <div className="hero-actions">
            <a className="primary-action" href="#modules">Explore platform <ArrowUpRight size={17} /></a>
            <span className="status"><i /> Foundation workspace</span>
          </div>
        </div>
        <aside className="hero-panel">
          <div className="panel-heading"><span>PLATFORM OVERVIEW</span><span className="live-dot" /></div>
          <div className="panel-brand"><div className="panel-icon"><ChefHat size={22} /></div><div><strong>X-Order</strong><small>Restaurant workspace</small></div></div>
          <div className="panel-rule" />
          <div className="panel-row"><span>Customer ordering</span><b>Planned</b></div>
          <div className="panel-row"><span>Kitchen workflow</span><b>Planned</b></div>
          <div className="panel-row"><span>Subscription billing</span><b>Planned</b></div>
          <div className="panel-foot">A clear foundation for a dependable product.</div>
        </aside>
      </section>

      <section id="modules" className="modules">
        <div className="section-heading"><div><span className="eyebrow">PRODUCT CAPABILITIES</span><h2>One connected system.</h2></div><p>Built around the daily work of restaurant teams.</p></div>
        <div className="module-grid">
          {modules.map(({ icon: Icon, title, detail }) => (
            <article className="module-card" key={title}>
              <span className="module-icon"><Icon size={19} /></span>
              <h3>{title}</h3><p>{detail}</p>
              <span className="module-arrow"><ArrowUpRight size={16} /></span>
            </article>
          ))}
        </div>
      </section>
      <footer><span>© {new Date().getFullYear()} X-Order</span><span>Built for restaurant teams.</span></footer>
    </main>
  );
}
