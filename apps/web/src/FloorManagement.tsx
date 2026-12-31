import { useEffect, useMemo, useState } from "react";
import { supabase } from "./lib/supabase";
import { Armchair, ArrowLeftRight, CirclePlus, RefreshCw, Save, Users } from "lucide-react";

type DiningTable = { id: string; table_code: string; display_name: string; capacity: number; zone: string; x_position: number; y_position: number; shape: "square" | "round" | "rectangle"; is_active: boolean };
type ActiveOrder = { id: string; table_no: string; status: string; total: number; created_at: string; customer_name: string };
const emptyForm: { id: string; table_code: string; display_name: string; capacity: string; zone: string; x_position: string; y_position: string; shape: DiningTable["shape"] } = { id: "", table_code: "", display_name: "", capacity: "2", zone: "Main", x_position: "10", y_position: "10", shape: "square" };

export default function FloorManagement({ restaurantId, currencyCode }: { restaurantId: string; currencyCode: string }) {
 const [tables,setTables]=useState<DiningTable[]>([]);
 const [orders,setOrders]=useState<ActiveOrder[]>([]);
 const [form,setForm]=useState(emptyForm);
 const [selectedZone,setSelectedZone]=useState("All");
 const [transferOrder,setTransferOrder]=useState("");
 const [targetTable,setTargetTable]=useState("");
 const [busy,setBusy]=useState(false);
 const [notice,setNotice]=useState("");
 async function load(){
  if(!supabase||!restaurantId)return;
  const [t,o]=await Promise.all([
   supabase.from("restaurant_tables").select("id,table_code,display_name,capacity,zone,x_position,y_position,shape,is_active").eq("restaurant_id",restaurantId).eq("is_active",true).order("table_code"),
   supabase.from("orders").select("id,table_no,status,total,created_at,customer_name").eq("restaurant_id",restaurantId).eq("order_type","dine_in").in("status",["new","accepted","preparing","ready","served"]).order("created_at",{ascending:false})
  ]);
  if(t.error||o.error)setNotice(t.error?.message??o.error?.message??"Could not load floor data.");
  setTables((t.data??[]) as DiningTable[]);setOrders((o.data??[]) as ActiveOrder[]);
 }
 useEffect(()=>{void load();if(!supabase)return;const channel=supabase.channel("floor-"+restaurantId).on("postgres_changes",{event:"*",schema:"public",table:"orders",filter:"restaurant_id=eq."+restaurantId},()=>void load()).on("postgres_changes",{event:"*",schema:"public",table:"restaurant_tables",filter:"restaurant_id=eq."+restaurantId},()=>void load()).subscribe();return()=>{void supabase?.removeChannel(channel)};},[restaurantId]);
 const zones=useMemo(()=>["All",...Array.from(new Set(tables.map(t=>t.zone||"Main")))], [tables]);
 const visible=tables.filter(t=>selectedZone==="All"||t.zone===selectedZone);
 const activeOrder=(tableCode:string)=>orders.find(o=>o.table_no===tableCode);
 function edit(t:DiningTable){setForm({id:t.id,table_code:t.table_code,display_name:t.display_name,capacity:String(t.capacity),zone:t.zone,x_position:String(t.x_position),y_position:String(t.y_position),shape:t.shape});}
 async function save(){
  if(!supabase)return;
  setBusy(true);setNotice("");
  const {error}=await supabase.rpc("save_restaurant_table",{p_restaurant_id:restaurantId,p_table_id:form.id||null,p_table_code:form.table_code,p_display_name:form.display_name,p_capacity:Number(form.capacity),p_zone:form.zone,p_x:Number(form.x_position),p_y:Number(form.y_position),p_shape:form.shape});
  setNotice(error?error.message:"Table saved.");if(!error){setForm(emptyForm);await load();}setBusy(false);
 }
 async function transfer(){
  if(!supabase||!transferOrder||!targetTable)return;
  setBusy(true);const {error}=await supabase.rpc("transfer_dine_in_order",{p_order_id:transferOrder,p_target_table_id:targetTable});
  setNotice(error?error.message:"Order transferred.");if(!error){setTransferOrder("");setTargetTable("");await load();}setBusy(false);
 }
 const transferOptions=tables.filter(t=>!orders.some(o=>o.table_no===t.table_code));
 return <section className="floor-panel">
  <div className="floor-heading"><div><span className="eyebrow">SERVICE OPERATIONS</span><h2><Armchair size={21}/> Floor & table management</h2><p>Manage dining tables, seating capacity, zones and active service status.</p></div><button className="quiet-button" onClick={()=>void load()}><RefreshCw size={15}/> Refresh</button></div>
  {notice&&<p className="notice" role="status">{notice}</p>}
  <div className="floor-toolbar"><div className="floor-zone-tabs">{zones.map(zone=><button key={zone} className={selectedZone===zone?"active":""} onClick={()=>setSelectedZone(zone)}>{zone}</button>)}</div><div className="floor-legend"><span><i className="table-dot available"/> Available</span><span><i className="table-dot occupied"/> Occupied</span></div></div>
  <div className="floor-canvas">{visible.length===0?<p className="inventory-empty">No tables in this zone. Add your first table below.</p>:visible.map(t=>{const order=activeOrder(t.table_code);return <button key={t.id} className={"floor-table "+t.shape+(order?" occupied":"")} style={{left:t.x_position+"%",top:t.y_position+"%"}} onClick={()=>edit(t)} title={"Edit "+t.display_name}>
   <b>{t.display_name}</b><span>{t.table_code} · <Users size={11}/> {t.capacity}</span><small>{order?order.status.toUpperCase():"AVAILABLE"}</small>
  </button>})}</div>
  <div className="floor-columns">
   <div className="floor-editor"><div className="inventory-list-heading"><h3><CirclePlus size={17}/> {form.id?"Edit table":"Add a table"}</h3><button className="quiet-button" onClick={()=>setForm(emptyForm)}>New</button></div>
    <div className="floor-form-grid">
     <label>Table code<input maxLength={20} value={form.table_code} onChange={e=>setForm({...form,table_code:e.target.value.toUpperCase()})} placeholder="T01"/></label>
     <label>Display name<input maxLength={60} value={form.display_name} onChange={e=>setForm({...form,display_name:e.target.value})} placeholder="Table 1"/></label>
     <label>Seats<input type="number" min="1" max="30" value={form.capacity} onChange={e=>setForm({...form,capacity:e.target.value})}/></label>
     <label>Zone<input maxLength={40} value={form.zone} onChange={e=>setForm({...form,zone:e.target.value})} placeholder="Main / Terrace"/></label>
     <label>Horizontal position (0–100)<input type="number" min="0" max="100" value={form.x_position} onChange={e=>setForm({...form,x_position:e.target.value})}/></label>
     <label>Vertical position (0–100)<input type="number" min="0" max="100" value={form.y_position} onChange={e=>setForm({...form,y_position:e.target.value})}/></label>
     <label>Shape<select value={form.shape} onChange={e=>setForm({...form,shape:e.target.value as typeof form.shape})}><option value="square">Square</option><option value="round">Round</option><option value="rectangle">Rectangle</option></select></label>
    </div><button className="primary-action" disabled={busy||!form.table_code.trim()||!form.display_name.trim()} onClick={()=>void save()}><Save size={15}/>{busy?"Saving…":"Save table"}</button>
   </div>
   <div className="floor-orders"><h3>Active dine-in orders</h3>{orders.length===0?<p className="ops-muted">No active dine-in orders.</p>:orders.map(o=><article className="floor-order" key={o.id}><div><b>{o.table_no||"Unassigned table"}</b><small>{o.customer_name||"Guest"} · {o.status}</small></div><strong>{currencyCode} {Number(o.total).toFixed(2)}</strong><button className="quiet-button" onClick={()=>{setTransferOrder(o.id);setTargetTable("");}}><ArrowLeftRight size={14}/> Transfer</button></article>)}
    {transferOrder&&<div className="floor-transfer"><label>Transfer selected order to<select value={targetTable} onChange={e=>setTargetTable(e.target.value)}><option value="">Choose available table</option>{transferOptions.map(t=><option key={t.id} value={t.id}>{t.display_name} ({t.table_code}) · {t.capacity} seats</option>)}</select></label><div><button className="quiet-button" onClick={()=>setTransferOrder("")}>Cancel</button><button className="primary-action" disabled={busy||!targetTable} onClick={()=>void transfer()}>Confirm transfer</button></div></div>}
   </div>
  </div>
 </section>;
}
