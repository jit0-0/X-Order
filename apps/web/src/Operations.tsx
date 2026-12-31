import { useEffect, useState } from "react";
import type { FormEvent } from "react";
import { supabase } from "./lib/supabase";
import { Plus, Trash2, ImagePlus, QrCode, Save, Utensils, Layers3, Armchair } from "lucide-react";

type Category = { id: string; name: string; sort_order: number; is_active: boolean };
type MenuItem = { id: string; name: string; description: string; price: number; category_id: string | null; category: string; image_url: string; available: boolean; is_active: boolean; prep_time_minutes: number | null; is_featured: boolean; sort_order: number };
type DiningTable = { id: string; table_code: string; display_name: string; capacity: number; qr_token: string; is_active: boolean };
type Profile = { name: string; description: string; phone: string; address: string; website_url: string; whatsapp: string; is_published: boolean; tables: number };

export default function Operations({ restaurantId, currencyCode }: { restaurantId: string; currencyCode: string }) {
  const [tab, setTab] = useState<"profile" | "menu" | "tables">("menu");
  const [profile, setProfile] = useState<Profile>({ name: "", description: "", phone: "", address: "", website_url: "", whatsapp: "", is_published: false, tables: 0 });
  const [categories, setCategories] = useState<Category[]>([]);
  const [items, setItems] = useState<MenuItem[]>([]);
  const [tables, setTables] = useState<DiningTable[]>([]);
  const [categoryName, setCategoryName] = useState("");
  const [item, setItem] = useState({ name: "", description: "", price: "", category_id: "", prep_time_minutes: "15" });
  const [tableNumber, setTableNumber] = useState("");
  const [tableCapacity, setTableCapacity] = useState("2");
  const [busy, setBusy] = useState(false);
  const [notice, setNotice] = useState("");
  const [uploading, setUploading] = useState<string | null>(null);

  async function load() {
    if (!supabase || !restaurantId) return;
    const [r,c,i,t] = await Promise.all([
      supabase.from("restaurants").select("name,description,phone,address,website_url,whatsapp,is_published,tables").eq("id",restaurantId).single(),
      supabase.from("menu_categories").select("id,name,sort_order,is_active").eq("restaurant_id",restaurantId).order("sort_order"),
      supabase.from("items").select("id,name,description,price,category_id,category,image_url,available,is_active,prep_time_minutes,is_featured,sort_order").eq("restaurant_id",restaurantId).order("sort_order"),
      supabase.from("restaurant_tables").select("id,table_code,display_name,capacity,qr_token,is_active").eq("restaurant_id",restaurantId).order("table_number")
    ]);
    if (r.data) setProfile({ name:r.data.name,description:r.data.description,phone:r.data.phone ?? "",address:r.data.address ?? "",website_url:r.data.website_url ?? "",whatsapp:r.data.whatsapp,is_published:r.data.is_published,tables:r.data.tables });
    if (c.data) setCategories(c.data);
    if (i.data) setItems(i.data as MenuItem[]);
    if (t.data) setTables(t.data);
    const error = r.error ?? c.error ?? i.error ?? t.error;
    if (error) setNotice(error.message);
  }
  useEffect(() => { void load(); }, [restaurantId]);

  async function saveProfile(e: FormEvent) {
    e.preventDefault(); if (!supabase) return; setBusy(true); setNotice("");
    const { error } = await supabase.from("restaurants").update({
      name:profile.name.trim(), description:profile.description, phone:profile.phone,
      address:profile.address, website_url:profile.website_url, whatsapp:profile.whatsapp,
      is_published:profile.is_published, updated_at:new Date().toISOString()
    }).eq("id",restaurantId);
    setNotice(error ? error.message : "Restaurant profile saved."); setBusy(false);
  }
  async function addCategory(e: FormEvent) {
    e.preventDefault(); if (!supabase) return; setBusy(true); setNotice("");
    const { data,error } = await supabase.from("menu_categories").insert({restaurant_id:restaurantId,name:categoryName.trim(),sort_order:categories.length}).select("id,name,sort_order,is_active").single();
    if (error) setNotice(error.message); else { setCategories(old=>[...old,data]); setCategoryName(""); setNotice("Category created."); }
    setBusy(false);
  }
  async function deleteCategory(id:string) {
    if (!supabase || !window.confirm("Delete this category? Existing menu items will remain uncategorized.")) return;
    const {error}=await supabase.from("menu_categories").delete().eq("id",id);
    if(error) setNotice(error.message); else {setCategories(old=>old.filter(x=>x.id!==id)); await load();}
  }
  async function addItem(e: FormEvent) {
    e.preventDefault(); if (!supabase) return;
    const price=Number(item.price);
    if (!Number.isFinite(price)||price<0) {setNotice("Enter a valid non-negative price.");return;}
    const category=categories.find(c=>c.id===item.category_id);
    setBusy(true);setNotice("");
    const {data,error}=await supabase.from("items").insert({
      restaurant_id:restaurantId,name:item.name.trim(),description:item.description.trim(),price,
      category_id:item.category_id||null,category:category?.name??"Menu",emoji:"",image_url:"",
      available:true,is_active:true,prep_time_minutes:Number(item.prep_time_minutes)||null,sort_order:items.length
    }).select("id,name,description,price,category_id,category,image_url,available,is_active,prep_time_minutes,is_featured,sort_order").single();
    if(error)setNotice(error.message);else{setItems(old=>[...old,data as MenuItem]);setItem({name:"",description:"",price:"",category_id:"",prep_time_minutes:"15"});setNotice("Menu item added.");}
    setBusy(false);
  }
  async function toggleAvailability(row:MenuItem) {
    if(!supabase)return; const {error}=await supabase.from("items").update({available:!row.available,updated_at:new Date().toISOString()}).eq("id",row.id);
    if(error)setNotice(error.message);else setItems(old=>old.map(x=>x.id===row.id?{...x,available:!row.available}:x));
  }
  async function deleteItem(id:string) {
    if(!supabase||!window.confirm("Delete this menu item?"))return;
    const {error}=await supabase.from("items").delete().eq("id",id);
    if(error)setNotice(error.message);else setItems(old=>old.filter(x=>x.id!==id));
  }
  async function uploadImage(id:string,file:File) {
    if(!supabase)return;
    if(!["image/jpeg","image/png","image/webp"].includes(file.type)||file.size>5*1024*1024){setNotice("Choose a JPG, PNG or WebP image under 5 MB.");return;}
    setUploading(id);setNotice("");
    const ext=file.type==="image/png"?"png":file.type==="image/webp"?"webp":"jpg";
    const path=restaurantId+"/"+id+"-"+Date.now()+"."+ext;
    const {error:uploadError}=await supabase.storage.from("restaurant-menu").upload(path,file,{contentType:file.type,upsert:true});
    if(uploadError){setNotice(uploadError.message);setUploading(null);return;}
    const {data}=supabase.storage.from("restaurant-menu").getPublicUrl(path);
    const {error}=await supabase.from("items").update({image_url:data.publicUrl,updated_at:new Date().toISOString()}).eq("id",id);
    if(error)setNotice(error.message);else{setItems(old=>old.map(x=>x.id===id?{...x,image_url:data.publicUrl}:x));setNotice("Image uploaded.");}
    setUploading(null);
  }
  async function addTable(e:FormEvent) {
    e.preventDefault();if(!supabase)return;
    setBusy(true);setNotice("");
    const {data,error}=await supabase.from("restaurant_tables").insert({restaurant_id:restaurantId,table_code:tableNumber.trim(),display_name:"",capacity:Number(tableCapacity)}).select("id,table_code,display_name,capacity,qr_token,is_active").single();
    if(error)setNotice(error.message);else{setTables(old=>[...old,data]);setTableNumber("");setNotice("Table and unique QR token created.");}
    setBusy(false);
  }
  async function deleteTable(id:string) {
    if(!supabase||!window.confirm("Remove this table?"))return;
    const {error}=await supabase.from("restaurant_tables").delete().eq("id",id);
    if(error)setNotice(error.message);else setTables(old=>old.filter(x=>x.id!==id));
  }

  return <section className="ops-section">
    <div className="ops-heading"><div><span className="eyebrow">RESTAURANT OPERATIONS</span><h2>Manage your restaurant</h2><p>Keep your profile, menu and dining tables up to date.</p></div><span className="ops-count">{items.length} menu items</span></div>
    <nav className="ops-tabs" aria-label="Restaurant management">
      <button className={tab==="menu"?"active":""} onClick={()=>setTab("menu")}><Utensils size={15}/> Menu</button>
      <button className={tab==="profile"?"active":""} onClick={()=>setTab("profile")}><Layers3 size={15}/> Profile</button>
      <button className={tab==="tables"?"active":""} onClick={()=>setTab("tables")}><Armchair size={15}/> Tables & QR</button>
    </nav>
    {tab==="profile"&&<form className="ops-panel ops-form" onSubmit={saveProfile}>
      <h3>Restaurant profile</h3><label>Restaurant name<input required value={profile.name} onChange={e=>setProfile({...profile,name:e.target.value})}/></label>
      <label>Description<textarea rows={3} value={profile.description} onChange={e=>setProfile({...profile,description:e.target.value})}/></label>
      <div className="ops-grid"><label>Phone<input value={profile.phone} onChange={e=>setProfile({...profile,phone:e.target.value})}/></label><label>WhatsApp<input value={profile.whatsapp} onChange={e=>setProfile({...profile,whatsapp:e.target.value})}/></label><label>Address<input value={profile.address} onChange={e=>setProfile({...profile,address:e.target.value})}/></label><label>Website<input type="url" value={profile.website_url} onChange={e=>setProfile({...profile,website_url:e.target.value})}/></label></div>
      <label className="ops-check"><input type="checkbox" checked={profile.is_published} onChange={e=>setProfile({...profile,is_published:e.target.checked})}/> Publish restaurant profile for customer discovery</label>
      <button className="primary-action" disabled={busy}><Save size={15}/> {busy?"Saving…":"Save profile"}</button>
    </form>}
    {tab==="menu"&&<div className="ops-grid-layout">
      <div className="ops-panel"><h3>Menu categories</h3><form className="ops-inline-form" onSubmit={addCategory}><input aria-label="New category name" placeholder="e.g. Momo, Drinks" required maxLength={80} value={categoryName} onChange={e=>setCategoryName(e.target.value)}/><button disabled={busy} aria-label="Add category"><Plus size={17}/></button></form>
        <div className="ops-category-list">{categories.map(c=><div key={c.id}><span>{c.name}</span><button onClick={()=>void deleteCategory(c.id)} aria-label={"Delete "+c.name}><Trash2 size={14}/></button></div>)}{!categories.length&&<p className="ops-muted">Add categories to organize your menu.</p>}</div>
      </div>
      <div className="ops-panel"><h3>Add menu item</h3><form className="ops-form" onSubmit={addItem}><label>Item name<input required maxLength={120} value={item.name} onChange={e=>setItem({...item,name:e.target.value})}/></label><label>Description<textarea rows={2} maxLength={500} value={item.description} onChange={e=>setItem({...item,description:e.target.value})}/></label><div className="ops-grid"><label>Price ({currencyCode})<input required type="number" min="0" step="0.01" value={item.price} onChange={e=>setItem({...item,price:e.target.value})}/></label><label>Preparation minutes<input type="number" min="1" max="240" value={item.prep_time_minutes} onChange={e=>setItem({...item,prep_time_minutes:e.target.value})}/></label></div><label>Category<select value={item.category_id} onChange={e=>setItem({...item,category_id:e.target.value})}><option value="">Uncategorized</option>{categories.map(c=><option key={c.id} value={c.id}>{c.name}</option>)}</select></label><button className="primary-action" disabled={busy}><Plus size={15}/> Add item</button></form></div>
      <div className="ops-panel ops-items"><h3>Menu items <span>{items.length}</span></h3>{items.map(row=><article className="ops-item" key={row.id}><div className="ops-thumb">{row.image_url?<img src={row.image_url} alt=""/>:<Utensils size={18}/>}</div><div className="ops-item-main"><b>{row.name}</b><small>{row.category} · {currencyCode} {Number(row.price).toFixed(2)}</small><small>{row.description}</small><label className="ops-check"><input type="checkbox" checked={row.available} onChange={()=>void toggleAvailability(row)}/> Available to order</label></div><div className="ops-item-actions"><label className="image-upload" title="Upload food image"><ImagePlus size={16}/><input type="file" accept="image/jpeg,image/png,image/webp" onChange={e=>{const file=e.target.files?.[0];if(file)void uploadImage(row.id,file);e.currentTarget.value="";}}/></label><button onClick={()=>void deleteItem(row.id)} aria-label={"Delete "+row.name}><Trash2 size={15}/></button>{uploading===row.id&&<small>Uploading…</small>}</div></article>)}{!items.length&&<p className="ops-muted">Your menu is empty. Add your first item above.</p>}</div>
    </div>}
    {tab==="tables"&&<div className="ops-panel"><h3>Dining tables and QR codes</h3><p className="ops-muted">Each table gets a unique, non-guessable QR token. Public QR ordering is activated in the ordering stage.</p><form className="ops-inline-form" onSubmit={addTable}><input required maxLength={32} placeholder="Table number / name" value={tableNumber} onChange={e=>setTableNumber(e.target.value)}/><input aria-label="Capacity" type="number" min="1" max="50" value={tableCapacity} onChange={e=>setTableCapacity(e.target.value)}/><button disabled={busy}><Plus size={17}/></button></form><div className="ops-table-list">{tables.map(t=><article key={t.id}><div><b>{t.display_name || "Table "+t.table_code}</b><small>{t.capacity} seats · {t.is_active ? "Active" : "Inactive"}</small></div><div className="ops-qr"><QrCode size={16}/><code>{t.qr_token}</code><button onClick={()=>void navigator.clipboard.writeText(t.qr_token)}>Copy token</button></div><button onClick={()=>void deleteTable(t.id)} aria-label="Delete table"><Trash2 size={15}/></button></article>)}{!tables.length&&<p className="ops-muted">No tables added yet.</p>}</div></div>}
    {notice&&<p className="notice" role="status">{notice}</p>}
  </section>;
}
