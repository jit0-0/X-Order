import { useEffect, useMemo, useState } from "react";
import type { FormEvent } from "react";
import { supabase } from "./lib/supabase";
import { ShoppingCart, Plus, Minus, ReceiptText, CreditCard, Search, RefreshCw, Printer, CheckCircle2 } from "lucide-react";

type MenuItem = { id: string; name: string; price: number; category: string; available: boolean; is_active: boolean };
type DiningTable = { id: string; table_code: string; display_name: string; is_active: boolean };
type CartLine = { item: MenuItem; quantity: number };
type PosOrder = { id: string; bill_number: string | null; total: number; subtotal: number; discount_amount: number; tax_amount: number; service_charge_amount: number; amount_paid: number; payment_status: string; status: string; order_type: string; table_no: string; customer_name: string; created_at: string; lines: {id:string;n:string;p:number;q:number}[] };

export default function CashierPOS({restaurantId,currencyCode,canConfigure=true}:{restaurantId:string;currencyCode:string;canConfigure?:boolean}) {
 const [items,setItems]=useState<MenuItem[]>([]);
 const [tables,setTables]=useState<DiningTable[]>([]);
 const [orders,setOrders]=useState<PosOrder[]>([]);
 const [cart,setCart]=useState<CartLine[]>([]);
 const [query,setQuery]=useState("");
 const [category,setCategory]=useState("All");
 const [orderType,setOrderType]=useState("dine_in");
 const [tableNo,setTableNo]=useState("");
 const [customerName,setCustomerName]=useState("");
 const [customerPhone,setCustomerPhone]=useState("");
 const [note,setNote]=useState("");
 const [discount,setDiscount]=useState("0");
 const [taxRate,setTaxRate]=useState("0");
 const [serviceRate,setServiceRate]=useState("0");
 const [settingsTax,setSettingsTax]=useState("0");
 const [settingsService,setSettingsService]=useState("0");
 const [payOrder,setPayOrder]=useState<PosOrder|null>(null);
 const [payAmount,setPayAmount]=useState("");
 const [payMethod,setPayMethod]=useState("cash");
 const [payReference,setPayReference]=useState("");
 const [busy,setBusy]=useState(false);
 const [notice,setNotice]=useState("");
 const [lastBill,setLastBill]=useState<PosOrder|null>(null);
 const categories=useMemo(()=>["All",...Array.from(new Set(items.map(i=>i.category||"Menu")))], [items]);
 const visibleItems=items.filter(i=>i.available&&i.is_active&&(category==="All"||i.category===category)&&i.name.toLowerCase().includes(query.toLowerCase()));
 const subtotal=cart.reduce((s,l)=>s+Number(l.item.price)*l.quantity,0);
 const discountAmount=Math.min(Math.max(Number(discount)||0,0),subtotal);
 const taxAmount=Math.round((subtotal-discountAmount)*(Number(taxRate)||0))/100;
 const serviceAmount=Math.round((subtotal-discountAmount)*(Number(serviceRate)||0))/100;
 const total=Math.max(0,subtotal-discountAmount+taxAmount+serviceAmount);
 function add(item:MenuItem){setCart(old=>{const found=old.find(l=>l.item.id===item.id);return found?old.map(l=>l.item.id===item.id?{...l,quantity:Math.min(20,l.quantity+1)}:l):[...old,{item,quantity:1}]});}
 function changeQty(id:string,delta:number){setCart(old=>old.map(l=>l.item.id===id?{...l,quantity:l.quantity+delta}:l).filter(l=>l.quantity>0));}
 async function load(){
  if(!supabase||!restaurantId)return;
  const [i,t,o,s]=await Promise.all([
   supabase.from("items").select("id,name,price,category,available,is_active").eq("restaurant_id",restaurantId).eq("available",true).eq("is_active",true).order("sort_order"),
   supabase.from("restaurant_tables").select("id,table_code,display_name,is_active").eq("restaurant_id",restaurantId).eq("is_active",true).order("table_code"),
   supabase.from("orders").select("id,bill_number,total,subtotal,discount_amount,tax_amount,service_charge_amount,amount_paid,payment_status,status,order_type,table_no,customer_name,created_at,lines").eq("restaurant_id",restaurantId).eq("source","staff").order("created_at",{ascending:false}).limit(30),
   supabase.from("restaurant_pos_settings").select("tax_rate,service_charge_rate").eq("restaurant_id",restaurantId).maybeSingle()
  ]);
  const err=i.error??t.error??o.error??s.error;if(err)setNotice(err.message);
  setItems(i.data??[]);setTables(t.data??[]);setOrders((o.data??[]) as PosOrder[]);
  const tax=String(s.data?.tax_rate??0), service=String(s.data?.service_charge_rate??0);
  setSettingsTax(tax);setSettingsService(service);setTaxRate(tax);setServiceRate(service);
 }
 useEffect(()=>{void load();},[restaurantId]);
 async function saveSettings(e:FormEvent){e.preventDefault();if(!supabase)return;setBusy(true);setNotice("");
  const {error}=await supabase.from("restaurant_pos_settings").upsert({restaurant_id:restaurantId,tax_rate:Number(settingsTax),service_charge_rate:Number(settingsService),updated_at:new Date().toISOString()},{onConflict:"restaurant_id"});
  if(error)setNotice(error.message);else{setTaxRate(settingsTax);setServiceRate(settingsService);setNotice("Tax and service charge settings saved. New bills will use these rates.");}
  setBusy(false);
 }
 async function createBill(){
  if(!supabase||!cart.length)return;setBusy(true);setNotice("");
  const {data,error}=await supabase.rpc("create_pos_order",{p_restaurant_id:restaurantId,p_lines:cart.map(l=>({item_id:l.item.id,quantity:l.quantity})),p_order_type:orderType,p_table_no:orderType==="dine_in"?tableNo:"",p_customer_name:customerName,p_customer_phone:customerPhone,p_note:note,p_discount_amount:discountAmount});
  if(error){setNotice(error.message);setBusy(false);return;}
  setNotice("Order created. Bill "+data.bill_number+" · "+currencyCode+" "+Number(data.total).toFixed(2));
  setCart([]);setDiscount("0");setCustomerName("");setCustomerPhone("");setNote("");
  await load();setBusy(false);
 }
 async function recordPayment(e:FormEvent){
  e.preventDefault();if(!supabase||!payOrder)return;setBusy(true);setNotice("");
  const amount=Number(payAmount);
  const {data,error}=await supabase.rpc("record_order_payment",{p_order_id:payOrder.id,p_method:payMethod,p_amount:amount,p_idempotency_key:crypto.randomUUID(),p_reference:payReference||null});
  if(error)setNotice(error.message);else setNotice("Payment recorded · "+data.payment_status+" · balance "+currencyCode+" "+Number(data.balance_due).toFixed(2));
  setPayOrder(null);setPayAmount("");setPayReference("");await load();setBusy(false);
 }
 return <section className="pos-shell">
  <div className="pos-heading"><div><span className="eyebrow">FRONT OF HOUSE</span><h2><ShoppingCart size={20}/> Cashier POS</h2><p>Create bills from live menu prices and record payments securely.</p></div><button className="quiet-button" onClick={()=>void load()}><RefreshCw size={14}/> Refresh</button></div>
  {notice&&<p className="notice" role="status">{notice}</p>}
  <div className="pos-layout">
   <div className="pos-menu-panel">
    <div className="pos-search"><Search size={16}/><input placeholder="Search menu items…" value={query} onChange={e=>setQuery(e.target.value)}/></div>
    <div className="pos-categories">{categories.map(c=><button key={c} className={category===c?"active":""} onClick={()=>setCategory(c)}>{c}</button>)}</div>
    <div className="pos-item-grid">{visibleItems.map(item=><button className="pos-item-tile" key={item.id} onClick={()=>add(item)}><span>{item.category||"Menu"}</span><b>{item.name}</b><strong>{currencyCode} {Number(item.price).toFixed(2)}</strong><small><Plus size={13}/> Add</small></button>)}{!visibleItems.length&&<p className="ops-muted">No available items match this search.</p>}</div>
   </div>
   <div className="pos-cart-panel">
    <div className="pos-cart-title"><h3><ShoppingCart size={17}/> Current bill</h3><span>{cart.reduce((n,l)=>n+l.quantity,0)} items</span></div>
    <div className="pos-order-options"><label>Order type<select value={orderType} onChange={e=>setOrderType(e.target.value)}><option value="dine_in">Dine in</option><option value="takeaway">Takeaway</option><option value="pickup">Pickup</option><option value="delivery">Delivery</option></select></label>{orderType==="dine_in"&&<label>Table<select value={tableNo} onChange={e=>setTableNo(e.target.value)}><option value="">No table selected</option>{tables.map(t=><option key={t.id} value={t.table_code}>{t.display_name||"Table "+t.table_code}</option>)}</select></label>}</div>
    <div className="pos-customer-fields"><input placeholder="Customer name (optional)" value={customerName} onChange={e=>setCustomerName(e.target.value)}/><input placeholder="Phone (optional)" value={customerPhone} onChange={e=>setCustomerPhone(e.target.value)}/></div>
    <div className="pos-cart-lines">{cart.map(line=><div className="pos-cart-line" key={line.item.id}><div><b>{line.item.name}</b><small>{currencyCode} {Number(line.item.price).toFixed(2)} each</small></div><div className="pos-qty"><button onClick={()=>changeQty(line.item.id,-1)} aria-label="Decrease"><Minus size={13}/></button><b>{line.quantity}</b><button onClick={()=>changeQty(line.item.id,1)} aria-label="Increase"><Plus size={13}/></button></div><strong>{currencyCode} {(Number(line.item.price)*line.quantity).toFixed(2)}</strong></div>)}{!cart.length&&<div className="pos-empty">Choose items from the menu to start a bill.</div>}</div>
    <label className="pos-note">Order note<input value={note} maxLength={300} onChange={e=>setNote(e.target.value)} placeholder="Special instructions"/></label>
    <label className="pos-note">Discount ({currencyCode})<input type="number" min="0" max={subtotal} step="0.01" value={discount} onChange={e=>setDiscount(e.target.value)}/></label>
    <div className="pos-totals"><div><span>Subtotal</span><b>{currencyCode} {subtotal.toFixed(2)}</b></div><div><span>Discount</span><b>− {currencyCode} {discountAmount.toFixed(2)}</b></div><div><span>Tax ({taxRate}%)</span><b>{currencyCode} {taxAmount.toFixed(2)}</b></div><div><span>Service ({serviceRate}%)</span><b>{currencyCode} {serviceAmount.toFixed(2)}</b></div><div className="pos-grand-total"><span>Total due</span><b>{currencyCode} {total.toFixed(2)}</b></div></div>
    <button className="primary-action pos-create-button" disabled={busy||!cart.length} onClick={()=>void createBill()}>{busy?"Creating…":"Create order & bill"} <ReceiptText size={16}/></button>
   </div>
  </div>
  {canConfigure&&<form className="pos-settings" onSubmit={saveSettings}><div><b>Billing configuration</b><small>Set rates approved for your restaurant. Applied to new bills only.</small></div><label>Tax %<input type="number" min="0" max="100" step="0.001" value={settingsTax} onChange={e=>setSettingsTax(e.target.value)}/></label><label>Service charge %<input type="number" min="0" max="100" step="0.001" value={settingsService} onChange={e=>setSettingsService(e.target.value)}/></label><button className="quiet-button" disabled={busy}>Save rates</button></form>}
  <div className="pos-orders-heading"><h3><ReceiptText size={17}/> Recent cashier bills</h3><span>Latest 30</span></div>
  <div className="pos-order-list">{orders.map(order=><article className="pos-order-card" key={order.id}><div className="pos-order-top"><div><b>{order.bill_number||("Order "+order.id.slice(0,8))}</b><small>{new Date(order.created_at).toLocaleString()} · {order.order_type.replace("_"," ")} {order.table_no?"· Table "+order.table_no:""}</small></div><span className={"status-pill status-"+order.payment_status}>{order.payment_status}</span></div><div className="pos-order-bottom"><div><strong>{currencyCode} {Number(order.total).toFixed(2)}</strong><small>Paid {currencyCode} {Number(order.amount_paid).toFixed(2)} · Due {currencyCode} {Math.max(0,Number(order.total)-Number(order.amount_paid)).toFixed(2)}</small></div>{order.payment_status!=="paid"&&order.payment_status!=="refunded"&&order.status!=="cancelled"&&order.status!=="rejected"&&<button className="primary-action" onClick={()=>{setPayOrder(order);setPayAmount((Number(order.total)-Number(order.amount_paid)).toFixed(2));}}><CreditCard size={14}/> Take payment</button>}</div></article>)}{!orders.length&&<div className="pos-empty">No cashier bills yet.</div>}</div>
  {payOrder&&<div className="pos-modal-backdrop" role="presentation"><form className="pos-payment-modal" onSubmit={recordPayment}><div className="pos-cart-title"><h3><CreditCard size={17}/> Record payment</h3><button type="button" className="quiet-button" onClick={()=>setPayOrder(null)}>Close</button></div><p>{payOrder.bill_number} · Balance {currencyCode} {(Number(payOrder.total)-Number(payOrder.amount_paid)).toFixed(2)}</p><label>Amount<input autoFocus type="number" min="0.01" max={Number(payOrder.total)-Number(payOrder.amount_paid)} step="0.01" required value={payAmount} onChange={e=>setPayAmount(e.target.value)}/></label><label>Payment method<select value={payMethod} onChange={e=>setPayMethod(e.target.value)}><option value="cash">Cash</option><option value="card">Card terminal (manual confirmation)</option><option value="bank_transfer">Bank transfer (verified manually)</option><option value="wallet_manual">Wallet (verified manually)</option><option value="other">Other</option></select></label><label>Reference / note<input maxLength={120} value={payReference} onChange={e=>setPayReference(e.target.value)} placeholder="Optional transaction reference"/></label><p className="fine-print">This records a payment confirmed by the cashier. It does not contact a bank, wallet or card gateway.</p><button className="primary-action" disabled={busy}>{busy?"Recording…":"Confirm payment"} <CheckCircle2 size={15}/></button></form></div>}
 </section>;
}
