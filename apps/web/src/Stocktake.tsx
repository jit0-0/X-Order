import { useEffect, useMemo, useState } from "react";
import { supabase } from "./lib/supabase";
import { ClipboardCheck, RefreshCw, Search, Scale } from "lucide-react";

type Ingredient = { id: string; name: string; unit: string; stock_quantity: number; average_unit_cost: number };
type StocktakeLine = { id: string; system_quantity: number; counted_quantity: number; variance: number; ingredients: { name: string; unit: string } | { name: string; unit: string }[] };
type Stocktake = { id: string; note: string; completed_at: string; stocktake_lines: StocktakeLine[] };

export default function Stocktake({ restaurantId, currencyCode }: { restaurantId: string; currencyCode: string }) {
  const [ingredients, setIngredients] = useState<Ingredient[]>([]);
  const [counts, setCounts] = useState<Record<string, string>>({});
  const [history, setHistory] = useState<Stocktake[]>([]);
  const [note, setNote] = useState("");
  const [search, setSearch] = useState("");
  const [busy, setBusy] = useState(false);
  const [notice, setNotice] = useState("");

  async function load() {
    if (!supabase || !restaurantId) return;
    const [stock, sessions] = await Promise.all([
      supabase.from("ingredients").select("id,name,unit,stock_quantity,average_unit_cost").eq("restaurant_id", restaurantId).eq("is_active", true).order("name"),
      supabase.from("stocktake_sessions").select("id,note,completed_at,stocktake_lines(id,system_quantity,counted_quantity,variance,ingredients(name,unit))").eq("restaurant_id", restaurantId).order("completed_at", { ascending: false }).limit(10)
    ]);
    if (stock.error || sessions.error) setNotice(stock.error?.message ?? sessions.error?.message ?? "Could not load stocktake data.");
    if (stock.data) setIngredients(stock.data as Ingredient[]);
    if (sessions.data) setHistory(sessions.data as unknown as Stocktake[]);
  }
  useEffect(() => { void load(); }, [restaurantId]);

  const filtered = useMemo(() => ingredients.filter(i => i.name.toLowerCase().includes(search.toLowerCase())), [ingredients, search]);
  const completedCount = ingredients.filter(i => counts[i.id] !== undefined && counts[i.id] !== "").length;
  async function submit() {
    if (!supabase || !ingredients.length) return;
    if (completedCount !== ingredients.length) { setNotice("Count every active ingredient before completing the stocktake."); return; }
    const payload = ingredients.map(i => ({ ingredient_id: i.id, counted_quantity: Number(counts[i.id]) }));
    if (payload.some(x => !Number.isFinite(x.counted_quantity) || x.counted_quantity < 0)) { setNotice("Counts must be zero or greater."); return; }
    setBusy(true); setNotice("");
    const { data, error } = await supabase.rpc("complete_stocktake", { p_restaurant_id: restaurantId, p_counts: payload, p_note: note.trim() });
    if (error) setNotice(error.message);
    else {
      setNotice("Stocktake completed. " + (data?.lines_counted ?? payload.length) + " ingredients reconciled; variances were recorded in the stock ledger.");
      setCounts({}); setNote("");
      await load();
    }
    setBusy(false);
  }

  return <section className="inventory-panel">
    <div className="inventory-heading"><div><span className="eyebrow">INVENTORY CONTROL</span><h2><Scale size={20}/> Stocktake & reconciliation</h2><p>Compare physical counts with system stock. Every variance becomes an auditable stock adjustment.</p></div><span className="inventory-count">{completedCount}/{ingredients.length} counted</span></div>
    {notice && <p className="notice" role="status">{notice}</p>}
    <div className="inventory-form">
      <div className="inventory-list-heading"><h3><ClipboardCheck size={17}/> Physical count</h3><label className="inventory-search"><Search size={14}/><input value={search} onChange={e => setSearch(e.target.value)} placeholder="Find ingredient"/></label></div>
      <p className="ops-muted">Count each ingredient in its recorded unit. A zero count is valid. The system quantity is shown for comparison but is not copied into the physical count field.</p>
      <div className="inventory-table-wrap"><table className="inventory-table">
        <thead><tr><th>INGREDIENT</th><th>SYSTEM STOCK</th><th>PHYSICAL COUNT</th><th>EST. VARIANCE</th><th>UNIT COST</th></tr></thead>
        <tbody>{filtered.map(i => {
          const entered = counts[i.id] ?? "";
          const variance = entered === "" ? null : Number(entered) - Number(i.stock_quantity);
          return <tr key={i.id}><td><b>{i.name}</b><small>{i.unit}</small></td><td>{Number(i.stock_quantity).toFixed(3)} {i.unit}</td><td><input className="stocktake-count-input" aria-label={"Physical count for " + i.name} type="number" min="0" step="0.001" value={entered} onChange={e => setCounts(old => ({ ...old, [i.id]: e.target.value }))}/></td><td className={variance === null ? "" : variance < 0 ? "quantity-negative" : variance > 0 ? "quantity-positive" : ""}>{variance === null ? "—" : (variance > 0 ? "+" : "") + variance.toFixed(3) + " " + i.unit}</td><td>{currencyCode} {Number(i.average_unit_cost).toFixed(2)}</td></tr>;
        })}</tbody>
      </table>{!filtered.length && <p className="inventory-empty">No matching ingredients.</p>}</div>
      <div className="inventory-actions"><label>Stocktake note<input value={note} maxLength={500} onChange={e => setNote(e.target.value)} placeholder="Count date, location or reason"/></label><button className="primary-action" disabled={busy || !ingredients.length || completedCount !== ingredients.length} onClick={() => void submit()}>{busy ? "Reconciling…" : "Complete stocktake"}</button></div>
    </div>
    <div className="inventory-list-heading"><h3>Recent stocktakes</h3><button className="quiet-button" onClick={() => void load()}><RefreshCw size={14}/> Refresh</button></div>
    {history.length === 0 ? <div className="inventory-empty">Completed stocktakes will appear here.</div> : history.map(session => {
      const lines = session.stocktake_lines ?? [];
      const changed = lines.filter(line => Number(line.variance) !== 0).length;
      return <article className="purchase-order-card" key={session.id}>
        <div className="purchase-order-title"><div><b>{new Date(session.completed_at).toLocaleString()}</b><small>{session.note || "No note"} · {lines.length} ingredients · {changed} variances</small></div><span className="status-pill status-received">Completed</span></div>
        <div className="stocktake-history-lines">{lines.map(line => { const ingredient = Array.isArray(line.ingredients) ? line.ingredients[0] : line.ingredients; return <div key={line.id}><span>{ingredient?.name ?? "Ingredient"}</span><small>{Number(line.system_quantity).toFixed(3)} → {Number(line.counted_quantity).toFixed(3)} {ingredient?.unit ?? ""}</small><b className={Number(line.variance) < 0 ? "quantity-negative" : Number(line.variance) > 0 ? "quantity-positive" : ""}>{Number(line.variance) > 0 ? "+" : ""}{Number(line.variance).toFixed(3)}</b></div>; })}</div>
      </article>;
    })}
  </section>;
}
