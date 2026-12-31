import { useEffect, useState } from "react";
import type { FormEvent } from "react";
import { supabase } from "./lib/supabase";
import { ClipboardList, Plus, Truck, CheckCircle2, RefreshCw } from "lucide-react";

type Ingredient = { id: string; name: string; unit: string; average_unit_cost: number };
type Supplier = { id: string; name: string };
type POLine = { id: string; ingredient_id: string; quantity_ordered: number; quantity_received: number; unit_cost: number; ingredients: { name: string; unit: string } | { name: string; unit: string }[] };
type PurchaseOrder = { id: string; order_number: string; status: string; subtotal: number; expected_at: string | null; suppliers: { name: string } | null; purchase_order_lines: POLine[] };
type DraftLine = { ingredient_id: string; quantity: string; unit_cost: string };

export default function Purchasing({ restaurantId, currencyCode }: { restaurantId: string; currencyCode: string }) {
  const [orders, setOrders] = useState<PurchaseOrder[]>([]);
  const [ingredients, setIngredients] = useState<Ingredient[]>([]);
  const [suppliers, setSuppliers] = useState<Supplier[]>([]);
  const [supplierId, setSupplierId] = useState("");
  const [expectedAt, setExpectedAt] = useState("");
  const [notes, setNotes] = useState("");
  const [draftLines, setDraftLines] = useState<DraftLine[]>([{ ingredient_id: "", quantity: "", unit_cost: "" }]);
  const [receipts, setReceipts] = useState<Record<string, string>>({});
  const [receiptKeys, setReceiptKeys] = useState<Record<string, string>>({});
  const [busy, setBusy] = useState(false);
  const [notice, setNotice] = useState("");

  async function load() {
    if (!supabase || !restaurantId) return;
    const [o, i, s] = await Promise.all([
      supabase.from("purchase_orders").select("id,order_number,status,subtotal,expected_at,suppliers(name),purchase_order_lines(id,ingredient_id,quantity_ordered,quantity_received,unit_cost,ingredients(name,unit))").eq("restaurant_id", restaurantId).order("created_at", { ascending: false }).limit(50),
      supabase.from("ingredients").select("id,name,unit,average_unit_cost").eq("restaurant_id", restaurantId).eq("is_active", true).order("name"),
      supabase.from("suppliers").select("id,name").eq("restaurant_id", restaurantId).eq("is_active", true).order("name")
    ]);
    if (o.data) setOrders(o.data as unknown as PurchaseOrder[]);
    if (i.data) setIngredients(i.data as Ingredient[]);
    if (s.data) setSuppliers(s.data as Supplier[]);
    const error = o.error ?? i.error ?? s.error;
    if (error) setNotice(error.message);
  }
  useEffect(() => { void load(); }, [restaurantId]);

  function updateLine(index: number, key: keyof DraftLine, value: string) {
    setDraftLines(old => old.map((line, i) => i === index ? { ...line, [key]: value } : line));
  }
  async function createPurchaseOrder(event: FormEvent) {
    event.preventDefault();
    if (!supabase) return;
    const valid = draftLines.filter(line => line.ingredient_id && Number(line.quantity) > 0 && Number(line.unit_cost) >= 0);
    if (!valid.length) { setNotice("Add at least one valid ingredient line."); return; }
    if (valid.length !== draftLines.length) { setNotice("Complete or remove every purchase-order line."); return; }
    if (new Set(valid.map(line => line.ingredient_id)).size !== valid.length) { setNotice("Use one line per ingredient."); return; }
    setBusy(true); setNotice("");
    const { data, error } = await supabase.rpc("create_purchase_order", {
      p_restaurant_id: restaurantId,
      p_supplier_id: supplierId || null,
      p_expected_at: expectedAt || null,
      p_notes: notes.trim(),
      p_lines: valid.map(line => ({ ingredient_id: line.ingredient_id, quantity: Number(line.quantity), unit_cost: Number(line.unit_cost) }))
    });
    if (error) setNotice(error.message);
    else {
      setNotice("Draft " + (data?.order_number ?? "purchase order") + " created. Review it, then mark it as sent.");
      setDraftLines([{ ingredient_id: "", quantity: "", unit_cost: "" }]);
      setNotes(""); setExpectedAt(""); setSupplierId("");
      await load();
    }
    setBusy(false);
  }
  async function markSent(id: string) {
    if (!supabase) return;
    setBusy(true); setNotice("");
    const { error } = await supabase.rpc("mark_purchase_order_sent", { p_purchase_order_id: id });
    setNotice(error ? error.message : "Purchase order marked as sent.");
    await load(); setBusy(false);
  }
  async function receive(order: PurchaseOrder) {
    if (!supabase) return;
    const lines = order.purchase_order_lines.map(line => ({ line_id: line.id, quantity: Number(receipts[line.id] || 0) })).filter(line => line.quantity > 0);
    if (!lines.length) { setNotice("Enter a received quantity for at least one line."); return; }
    const requestFingerprint = order.id + ":" + JSON.stringify(lines);
    const idempotencyKey = receiptKeys[requestFingerprint] ?? crypto.randomUUID();
    setReceiptKeys(old => ({ ...old, [requestFingerprint]: idempotencyKey }));
    setBusy(true); setNotice("");
    const { data, error } = await supabase.rpc("receive_purchase_order", {
      p_purchase_order_id: order.id,
      p_receipts: lines,
      p_idempotency_key: idempotencyKey
    });
    setNotice(error ? error.message : "Stock received and ledger updated (" + (data?.lines_received ?? lines.length) + " lines).");
    if (!error) {
      setReceipts(old => { const next = { ...old }; order.purchase_order_lines.forEach(line => delete next[line.id]); return next; });
      setReceiptKeys(old => { const next = { ...old }; delete next[requestFingerprint]; return next; });
    }
    await load(); setBusy(false);
  }

  return <section className="inventory-panel">
    <div className="inventory-heading"><div><span className="eyebrow">PROCUREMENT</span><h2><ClipboardList size={20}/> Purchasing & receiving</h2><p>Create supplier orders and receive stock into your ingredient ledger.</p></div><span className="inventory-count">{orders.length} orders</span></div>
    {notice && <p className="notice" role="status">{notice}</p>}
    <form className="inventory-form" onSubmit={createPurchaseOrder}>
      <h3><Plus size={16}/> New purchase order</h3>
      <div className="inventory-form-grid">
        <label>Supplier<select value={supplierId} onChange={e => setSupplierId(e.target.value)}><option value="">Choose supplier (optional)</option>{suppliers.map(s => <option key={s.id} value={s.id}>{s.name}</option>)}</select></label>
        <label>Expected date<input type="date" value={expectedAt} onChange={e => setExpectedAt(e.target.value)}/></label>
      </div>
      {draftLines.map((line, index) => <div className="inventory-form-grid" key={index}>
        <label>Ingredient<select required value={line.ingredient_id} onChange={e => updateLine(index, "ingredient_id", e.target.value)}><option value="">Choose ingredient</option>{ingredients.map(i => <option key={i.id} value={i.id}>{i.name} ({i.unit})</option>)}</select></label>
        <label>Quantity<input required type="number" min="0.001" step="0.001" value={line.quantity} onChange={e => updateLine(index, "quantity", e.target.value)}/></label>
        <label>Unit cost ({currencyCode})<input required type="number" min="0" step="0.01" value={line.unit_cost} onChange={e => updateLine(index, "unit_cost", e.target.value)}/></label>
        {index > 0 && <button type="button" className="quiet-button" onClick={() => setDraftLines(old => old.filter((_, i) => i !== index))}>Remove line</button>}
      </div>)}
      <div className="inventory-actions"><button type="button" className="quiet-button" onClick={() => setDraftLines(old => [...old, { ingredient_id: "", quantity: "", unit_cost: "" }])}><Plus size={15}/> Add line</button><label>Notes<input value={notes} maxLength={500} onChange={e => setNotes(e.target.value)} placeholder="Delivery instructions or reference"/></label><button className="primary-action" disabled={busy || ingredients.length === 0}>{busy ? "Saving…" : "Create draft"}</button></div>
    </form>
    <div className="inventory-list-heading"><h3><Truck size={17}/> Purchase orders</h3><button className="quiet-button" onClick={() => void load()}><RefreshCw size={14}/> Refresh</button></div>
    {orders.length === 0 ? <div className="inventory-empty">No purchase orders yet. Create your first draft above.</div> : orders.map(order => <article className="purchase-order-card" key={order.id}>
      <div className="purchase-order-title"><div><b>{order.order_number}</b><small>{order.suppliers?.name ?? "No supplier"} · {order.expected_at ?? "No expected date"}</small></div><span className={"status-pill status-" + order.status}>{order.status.replace("_", " ")}</span></div>
      <div className="purchase-order-lines">{order.purchase_order_lines.map(line => { const ing = Array.isArray(line.ingredients) ? line.ingredients[0] : line.ingredients; const remaining = Number(line.quantity_ordered) - Number(line.quantity_received); return <div className="purchase-order-line" key={line.id}><span>{ing?.name ?? "Ingredient"}<small>{line.quantity_received} / {line.quantity_ordered} {ing?.unit ?? ""} · {currencyCode} {Number(line.unit_cost).toFixed(2)} / unit</small></span>{order.status === "sent" || order.status === "partially_received" ? <input aria-label={"Receive " + (ing?.name ?? "ingredient")} type="number" min="0" max={remaining} step="0.001" placeholder={"Remaining " + remaining} value={receipts[line.id] ?? ""} onChange={e => setReceipts(old => ({ ...old, [line.id]: e.target.value }))}/> : null}</div>; })}</div>
      <div className="purchase-order-footer"><b>{currencyCode} {Number(order.subtotal).toFixed(2)}</b>{order.status === "draft" ? <button className="primary-action" disabled={busy} onClick={() => void markSent(order.id)}>Mark as sent</button> : order.status === "sent" || order.status === "partially_received" ? <button className="primary-action" disabled={busy} onClick={() => void receive(order)}><CheckCircle2 size={15}/> Receive stock</button> : null}</div>
    </article>)}
  </section>;
}
