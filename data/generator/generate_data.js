// =====================================================================
// generate_data.js - synthetic operational database for the fictional
// retailer Caspian Lane (Azerbaijan), Jan 2023 - Dec 2025.
//
// SYNTHETIC DATA. No real company, customer or employee is described.
// Deterministic: fixed seed, identical CSV files on every run.
// Usage:  node generate_data.js            (writes ../*.csv)
//
// Behaviour built in (so that the SQL analysis has something to find):
//  - customer-level purchase rates (heavy tail) and churn -> retention curves
//  - seasonality: Novruz (March), back-to-school, Black Friday, New Year
//  - Mobile App launched 15 Jun 2023; online share grows every year
//  - new stores: Khirdalan (Apr 2024), Shirvan (Sep 2024); Guba loses customers
//    to a competitor from 2024
//  - product lifecycle: Nova X2 phones replace Nova X (Mar 2025), Earbuds Pro 2
//    replace Earbuds Pro, Smart TV and Tablet decline, Robot Vacuum grows
//  - annual price / cost increases; Electronics costs rise faster than prices
//  - employees with different selling skill and discount habits, staff turnover
//  - Business (B2B) customers buy more often and in larger quantities
//  - cancellations, item-level returns, split payments, instalment plans
//  - monthly revenue targets per store = prior-year actual x growth goal
// =====================================================================
'use strict';
const fs = require('fs');
const path = require('path');

// ---------- deterministic random ----------
let seed = 20251231 >>> 0;
function rnd() { // mulberry32
  seed = (seed + 0x6D2B79F5) >>> 0; let t = seed;
  t = Math.imul(t ^ (t >>> 15), t | 1); t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
  return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
}
const randint = (a, b) => a + Math.floor(rnd() * (b - a + 1));
const pick = arr => arr[Math.floor(rnd() * arr.length)];
function pickW(items, weights) {
  let s = 0; for (const w of weights) s += w;
  let r = rnd() * s;
  for (let i = 0; i < items.length; i++) { r -= weights[i]; if (r < 0) return items[i]; }
  return items[items.length - 1];
}
function gauss() { const u = 1 - rnd(), v = rnd(); return Math.sqrt(-2 * Math.log(u)) * Math.cos(2 * Math.PI * v); }
function gamma(k, theta) { // Marsaglia-Tsang
  if (k < 1) return gamma(k + 1, theta) * Math.pow(rnd(), 1 / k);
  const d = k - 1 / 3, c = 1 / Math.sqrt(9 * d);
  for (;;) {
    let x, v; do { x = gauss(); v = 1 + c * x; } while (v <= 0);
    v = v * v * v; const u = rnd();
    if (u < 1 - 0.0331 * x ** 4 || Math.log(u) < 0.5 * x * x + d * (1 - v + Math.log(v))) return d * v * theta;
  }
}
const expo = mean => -Math.log(1 - rnd()) * mean;

// ---------- dates (UTC day numbers) ----------
const DAY = 86400000;
const D = s => Math.round(Date.parse(s + 'T00:00:00Z') / DAY);
const iso = d => new Date(d * DAY).toISOString().slice(0, 10);
const yearOf = d => new Date(d * DAY).getUTCFullYear();
const monthOf = d => new Date(d * DAY).getUTCMonth() + 1;
const domOf = d => new Date(d * DAY).getUTCDate();
const START = D('2023-01-01'), END = D('2025-12-31');
const round2 = x => Math.round(x * 100 + Number.EPSILON) / 100;

// ---------- reference data ----------
const REGIONS = ['Baku', 'Absheron-Khizi', 'Ganja-Dashkasan', 'Central Aran', 'Shaki-Zagatala', 'Lankaran-Astara', 'Guba-Khachmaz', 'Shirvan-Salyan', 'Nakhchivan'];
const CITIES = [ // name, region, customer weight
  ['Baku', 'Baku', 44], ['Sumgait', 'Absheron-Khizi', 9], ['Khirdalan', 'Absheron-Khizi', 4], ['Ganja', 'Ganja-Dashkasan', 10],
  ['Mingachevir', 'Central Aran', 4.5], ['Yevlakh', 'Central Aran', 2.5], ['Shaki', 'Shaki-Zagatala', 4], ['Zagatala', 'Shaki-Zagatala', 2],
  ['Lankaran', 'Lankaran-Astara', 5], ['Guba', 'Guba-Khachmaz', 4], ['Shirvan', 'Shirvan-Salyan', 3], ['Nakhchivan', 'Nakhchivan', 5]];
const cityId = n => CITIES.findIndex(c => c[0] === n) + 1;

const CATEGORIES = ['Electronics', 'Home Appliances', 'Furniture', 'Office Supplies', 'Sports & Outdoors'];
const SUBCATS = [ // name, category
  ['Mobile Phones', 'Electronics'], ['Computers', 'Electronics'], ['Audio & TV', 'Electronics'], ['Accessories', 'Electronics'],
  ['Large Appliances', 'Home Appliances'], ['Climate Control', 'Home Appliances'], ['Small Appliances', 'Home Appliances'],
  ['Office Furniture', 'Furniture'], ['Home Furniture', 'Furniture'],
  ['Paper & Stationery', 'Office Supplies'], ['Printing', 'Office Supplies'],
  ['Fitness Equipment', 'Sports & Outdoors'], ['Outdoor & Cycling', 'Sports & Outdoors'], ['Team Sports', 'Sports & Outdoors']];
const subId = n => SUBCATS.findIndex(s => s[0] === n) + 1;

// sku, name, subcategory, 2025 list price, 2025 unit cost, popularity, launch, discontinued, trend[2023,2024,2025]
const P = [
  ['EL-MP-001', 'Smartphone Nova X 128GB', 'Mobile Phones', 899, 772, 5, '2022-03-01', '2025-09-30', [1, 1, 1]],
  ['EL-MP-002', 'Smartphone Nova X Pro 256GB', 'Mobile Phones', 1649, 1430, 3, '2022-03-01', '2025-09-30', [1, 1, 1]],
  ['EL-MP-003', 'Smartphone Lite A5 64GB', 'Mobile Phones', 389, 322, 5, '2021-09-01', null, [1, 1, 0.9]],
  ['EL-CP-004', 'Laptop UltraBook 14-inch', 'Computers', 1899, 1610, 3, '2022-06-01', null, [1, 1, 1.05]],
  ['EL-CP-005', 'Gaming Laptop 16-inch', 'Computers', 2799, 2395, 1.6, '2022-06-01', null, [1, 1.05, 1.1]],
  ['EL-CP-006', 'Tablet Tab 11', 'Computers', 749, 628, 2.5, '2021-10-01', null, [1, 0.78, 0.55]],
  ['EL-AV-007', 'Smart TV 55-inch 4K', 'Audio & TV', 1299, 1092, 2.6, '2021-08-01', null, [1, 0.8, 0.6]],
  ['EL-AV-008', 'Wireless Earbuds Pro', 'Audio & TV', 189, 121, 5, '2021-11-01', '2024-12-31', [1, 0.9, 1]],
  ['EL-AV-009', 'Bluetooth Speaker Mini', 'Audio & TV', 129, 83, 4, '2022-02-01', null, [1, 1, 1]],
  ['EL-AC-010', 'Smart Watch S3', 'Accessories', 349, 262, 3.5, '2022-09-01', null, [1, 1.2, 1.4]],
  ['EL-AC-011', 'Power Bank 20000mAh', 'Accessories', 59, 31, 6, '2021-05-01', null, [1, 1, 1]],
  ['EL-AC-012', 'USB-C Fast Charger 65W', 'Accessories', 45, 22, 6, '2022-01-01', null, [1, 1, 1]],
  ['EL-AC-013', 'Phone Case and Screen Guard Set', 'Accessories', 29, 11, 7, '2021-01-01', null, [1, 1, 1]],
  ['EL-AV-045', 'Wireless Earbuds Pro 2', 'Audio & TV', 209, 129, 5, '2024-09-01', null, [1, 1, 1]],
  ['EL-MP-046', 'Smartphone Nova X2 128GB', 'Mobile Phones', 949, 812, 5, '2025-03-01', null, [1, 1, 1]],
  ['EL-MP-047', 'Smartphone Nova X2 Pro 256GB', 'Mobile Phones', 1749, 1505, 3, '2025-03-01', null, [1, 1, 1]],
  ['HA-LA-014', 'Refrigerator No-Frost 350L', 'Large Appliances', 1349, 1050, 2.2, '2021-03-01', null, [1, 1, 1]],
  ['HA-LA-015', 'Washing Machine 8kg', 'Large Appliances', 999, 770, 2.2, '2021-03-01', null, [1, 1, 1]],
  ['HA-LA-016', 'Dishwasher 12 Place', 'Large Appliances', 899, 690, 1.3, '2022-04-01', null, [1, 1.1, 1.2]],
  ['HA-CC-017', 'Air Conditioner 12000 BTU', 'Climate Control', 1199, 880, 2, '2021-04-01', null, [1, 1, 1]],
  ['HA-CC-018', 'Oil Radiator Heater', 'Climate Control', 179, 118, 2, '2021-10-01', null, [1, 1, 1]],
  ['HA-SA-019', 'Robot Vacuum Cleaner', 'Small Appliances', 549, 395, 1.6, '2022-05-01', null, [1, 1.45, 2.0]],
  ['HA-SA-020', 'Coffee Machine Barista', 'Small Appliances', 469, 330, 1.8, '2022-02-01', null, [1, 1.1, 1.15]],
  ['HA-SA-021', 'Microwave Oven 25L', 'Small Appliances', 239, 168, 2.4, '2021-02-01', null, [1, 1, 1]],
  ['HA-SA-022', 'Blender 1200W', 'Small Appliances', 119, 74, 2.6, '2021-02-01', null, [1, 1, 1]],
  ['HA-SA-023', 'Electric Kettle 1.7L', 'Small Appliances', 49, 27, 3.5, '2021-02-01', null, [1, 1, 1]],
  ['FU-OF-024', 'Ergonomic Office Chair', 'Office Furniture', 329, 196, 2.6, '2021-06-01', null, [1, 1.05, 1.1]],
  ['FU-OF-025', 'Office Desk 140cm', 'Office Furniture', 459, 285, 1.6, '2021-06-01', null, [1, 1, 1]],
  ['FU-OF-026', 'Filing Cabinet 3-Drawer', 'Office Furniture', 219, 134, 1, '2021-06-01', null, [1, 0.95, 0.9]],
  ['FU-HF-027', '3-Seat Sofa', 'Home Furniture', 1590, 1010, 1.2, '2021-09-01', null, [1, 1, 1]],
  ['FU-HF-028', 'Wardrobe 2-Door', 'Home Furniture', 879, 560, 1.3, '2021-09-01', null, [1, 1, 1]],
  ['FU-HF-029', 'Dining Table Set (6 Chairs)', 'Home Furniture', 1290, 815, 1, '2021-09-01', null, [1, 1.05, 1.1]],
  ['FU-HF-030', 'Bed Frame 160x200', 'Home Furniture', 749, 470, 1.3, '2021-09-01', null, [1, 1, 1]],
  ['FU-HF-031', 'Bookshelf 5-Tier', 'Home Furniture', 159, 92, 2, '2021-09-01', null, [1, 1, 1]],
  ['FU-HF-048', 'Corner Sofa L-Shape', 'Home Furniture', 1890, 1180, 1, '2024-03-01', null, [1, 1, 1.3]],
  ['OS-PS-032', 'A4 Copy Paper (5 Reams)', 'Paper & Stationery', 32, 21, 4, '2020-01-01', null, [1, 1, 1]],
  ['OS-PS-033', 'Ballpoint Pens (Box of 50)', 'Paper & Stationery', 14, 6.5, 3, '2020-01-01', null, [1, 1, 1]],
  ['OS-PS-034', 'Notebook Set A5 (5 pcs)', 'Paper & Stationery', 18, 8.2, 3, '2020-01-01', null, [1, 1, 1]],
  ['OS-PS-035', 'Desk Organizer Set', 'Paper & Stationery', 39, 19, 1.6, '2021-01-01', null, [1, 1, 1]],
  ['OS-PR-036', 'Laser Printer Mono', 'Printing', 389, 295, 1.2, '2021-01-01', null, [1, 1, 1]],
  ['OS-PR-037', 'Printer Toner Cartridge', 'Printing', 95, 52, 2.6, '2021-01-01', null, [1, 1, 1]],
  ['SP-FE-038', 'Treadmill Foldable', 'Fitness Equipment', 1490, 1065, 0.8, '2021-12-01', null, [1, 1, 1]],
  ['SP-FE-039', 'Dumbbell Set 20kg', 'Fitness Equipment', 119, 72, 2, '2021-12-01', null, [1, 1, 1]],
  ['SP-FE-040', 'Yoga Mat Premium', 'Fitness Equipment', 39, 17, 3, '2021-12-01', null, [1, 1.1, 1.2]],
  ['SP-FE-041', 'Fitness Tracker Band', 'Fitness Equipment', 89, 52, 3, '2021-12-01', null, [1, 0.8, 0.6]],
  ['SP-OC-042', 'Mountain Bike 27.5-inch', 'Outdoor & Cycling', 899, 640, 1.2, '2022-03-01', null, [1, 1, 1]],
  ['SP-OC-043', 'Camping Tent 4-Person', 'Outdoor & Cycling', 239, 150, 1.4, '2022-03-01', null, [1, 1, 1]],
  ['SP-TS-044', 'Football Pro Match Ball', 'Team Sports', 49, 26, 2.2, '2022-01-01', null, [1, 1, 1]]];
const products = P.map((p, i) => ({
  id: i + 1, sku: p[0], name: p[1], sub: p[2], cat: SUBCATS[subId(p[2]) - 1][1], price: p[3], cost: p[4], pop: p[5],
  launch: D(p[6]), disc: p[7] ? D(p[7]) : null, trend: p[8]
}));
// annual list-price and unit-cost increases (Electronics: costs rise faster than prices)
const INFL = { 'Electronics': [0.03, 0.055], 'Home Appliances': [0.05, 0.04], 'Furniture': [0.05, 0.04], 'Office Supplies': [0.04, 0.04], 'Sports & Outdoors': [0.05, 0.04] };
function priceIn(p, y) {
  const k = 2025 - y, [pi, ci] = INFL[p.cat];
  const price = p.price >= 100 ? Math.round(p.price / Math.pow(1 + pi, k)) : round2(Math.round(p.price / Math.pow(1 + pi, k) * 2) / 2);
  return { price, cost: round2(p.cost / Math.pow(1 + ci, k)) };
}

// ---------- stores ----------
// name, type, channel, city, open, close, floor m2, size factor
const S = [
  ['Baku 28 Mall', 'PHYSICAL', 'In-Store', 'Baku', '2018-05-01', null, 1400, 1.5],
  ['Baku Ganjlik', 'PHYSICAL', 'In-Store', 'Baku', '2019-03-01', null, 1100, 1.2],
  ['Baku Yasamal', 'PHYSICAL', 'In-Store', 'Baku', '2020-09-01', null, 750, 0.9],
  ['Baku Khatai', 'PHYSICAL', 'In-Store', 'Baku', '2021-04-01', null, 700, 0.85],
  ['Sumgait Center', 'PHYSICAL', 'In-Store', 'Sumgait', '2019-10-01', null, 650, 1],
  ['Khirdalan', 'PHYSICAL', 'In-Store', 'Khirdalan', '2024-04-15', null, 420, 1],
  ['Ganja Central', 'PHYSICAL', 'In-Store', 'Ganja', '2019-06-01', null, 800, 1],
  ['Mingachevir', 'PHYSICAL', 'In-Store', 'Mingachevir', '2020-04-01', null, 450, 1],
  ['Shaki', 'PHYSICAL', 'In-Store', 'Shaki', '2021-05-01', null, 380, 1],
  ['Lankaran', 'PHYSICAL', 'In-Store', 'Lankaran', '2020-11-01', null, 480, 1],
  ['Guba', 'PHYSICAL', 'In-Store', 'Guba', '2021-07-01', null, 360, 1],
  ['Shirvan', 'PHYSICAL', 'In-Store', 'Shirvan', '2024-09-01', null, 400, 1],
  ['Nakhchivan', 'PHYSICAL', 'In-Store', 'Nakhchivan', '2020-08-01', null, 520, 1],
  ['Website', 'ONLINE', 'Website', null, '2019-01-01', null, null, 1],
  ['Mobile App', 'ONLINE', 'Mobile App', null, '2023-06-15', null, null, 1],
  ['Marketplace (Partner)', 'ONLINE', 'Marketplace', null, '2021-02-01', null, null, 1]];
const stores = S.map((s, i) => ({ id: i + 1, name: s[0], type: s[1], channel: s[2], city: s[3], open: D(s[4]), close: s[5] ? D(s[5]) : null, area: s[6], size: s[7] }));
const storeByChannel = ch => stores.find(s => s.channel === ch);
// customers in towns without (an open) store shop at the nearest one
const NEAREST = { Khirdalan: 'Sumgait', Yevlakh: 'Mingachevir', Zagatala: 'Shaki', Shirvan: 'Baku' };
function physicalStoreFor(city, day) {
  const own = stores.filter(s => s.type === 'PHYSICAL' && s.city === city && s.open <= day);
  // some customers keep shopping at the store they used before their own town got one
  if (own.length && NEAREST[city] && rnd() < 0.15) return physicalStoreFor(NEAREST[city], day);
  if (own.length) return own.length === 1 ? own[0] : pickW(own, own.map(s => s.size));
  return physicalStoreFor(NEAREST[city] || 'Baku', day);
}

// ---------- names ----------
const MALE = ['Elvin', 'Rashad', 'Orkhan', 'Farid', 'Tural', 'Kamran', 'Nijat', 'Emil', 'Murad', 'Ilkin', 'Anar', 'Ramil', 'Samir', 'Vusal', 'Zaur', 'Javid', 'Ali', 'Huseyn', 'Rufat', 'Elchin', 'Togrul', 'Ayaz', 'Fuad', 'Shahin', 'Nihad', 'Rauf', 'Kanan', 'Vugar', 'Eldar', 'Mahir', 'Teymur', 'Agil', 'Ruslan', 'Sanan', 'Bahruz'];
const FEMALE = ['Aysel', 'Leyla', 'Gunel', 'Nigar', 'Sevinj', 'Aynur', 'Narmin', 'Lala', 'Fidan', 'Konul', 'Sabina', 'Ulviyya', 'Gulnar', 'Nargiz', 'Aytan', 'Zarina', 'Shahla', 'Turkan', 'Jamila', 'Sevda', 'Afag', 'Lamiya', 'Ilaha', 'Khadija', 'Arzu', 'Gunay', 'Nazrin', 'Sona', 'Rena', 'Vusala', 'Samira', 'Tamilla', 'Kamala', 'Ulkar', 'Sima'];
const SUR = ['Mammadov', 'Aliyev', 'Huseynov', 'Hasanov', 'Guliyev', 'Ismayilov', 'Abbasov', 'Rzayev', 'Babayev', 'Jafarov', 'Mustafayev', 'Karimov', 'Ibrahimov', 'Rahimov', 'Nasirov', 'Valiyev', 'Safarov', 'Akhundov', 'Bayramov', 'Suleymanov', 'Gasimov', 'Musayev', 'Orujov', 'Asadov', 'Novruzov', 'Zeynalov', 'Agayev', 'Hajiyev', 'Salimov', 'Taghiyev', 'Mehdiyev', 'Alakbarov', 'Garayev', 'Shukurov'];
const surname = male => { const s = pick(SUR); return male ? s : s + 'a'; };
const COMPANY_A = ['Caspian', 'Absheron', 'Khazar', 'Ganja', 'Silk Way', 'Kur', 'Araz', 'Shirvan', 'Goygol', 'Nizami', 'Baku City', 'Gilan', 'Qafqaz', 'Murov', 'Samur', 'Shahdag', 'Talysh', 'Karabakh', 'Lankaran', 'Icherisheher', 'Sahil', 'Neftchi', 'Mingachevir', 'Bina', 'Novkhani', 'Zira', 'Gabala', 'Tovuz', 'Astara', 'Hirkan'];
const COMPANY_B = ['Build', 'Logistics', 'Consulting', 'Trade', 'Engineering', 'Education Centre', 'Clinic', 'Hotel', 'Law Office', 'Design Studio', 'Agro', 'Tech', 'Print House', 'Office Services', 'Audit', 'Pharmacy', 'Restaurant Group', 'Real Estate', 'Insurance Agency', 'Media'];
const usedCompanies = new Set();
function companyName() { for (;;) { const n = `${pick(COMPANY_A)} ${pick(COMPANY_B)} ${pick(['LLC', 'LLC', 'LLC', 'OJSC'])}`; if (!usedCompanies.has(n)) { usedCompanies.add(n); return n; } } }

// ---------- employees ----------
const employees = []; let empSeq = 0;
function addEmp(first, last, title, storeId, managerId, hire, term, skill, discBias) {
  const e = { id: ++empSeq, first, last, title, storeId, managerId, hire, term, skill, discBias }; employees.push(e); return e;
}
const head = addEmp('Rauf', 'Gasimov', 'Head of Retail', null, null, D('2017-09-01'), null, 0, 0);
const STAFF = { 'Baku 28 Mall': 6, 'Baku Ganjlik': 5, 'Baku Yasamal': 4, 'Baku Khatai': 4, 'Sumgait Center': 3, 'Ganja Central': 4 };
for (const st of stores.filter(s => s.type === 'PHYSICAL')) {
  const male = rnd() < 0.55;
  const mgr = addEmp(pick(male ? MALE : FEMALE), surname(male), 'Store Manager', st.id, head.id, Math.max(st.open - randint(20, 60), D('2017-01-01')), null, 0.5, 0);
  const n = STAFF[st.name] || 2 + (rnd() < 0.5 ? 1 : 0);
  for (let k = 0; k < n; k++) {
    let hire = Math.max(st.open - randint(5, 30), Math.min(START - randint(30, 900), st.open + randint(0, 60)));
    if (st.open > START) hire = st.open - randint(5, 25);
    // one chain of people per position: leave -> replacement hired ~1 month later
    for (;;) {
      const m = rnd() < 0.5;
      const skill = Math.exp(gauss() * 0.35);
      const discBias = gauss() * 0.6 + (rnd() < 0.12 ? 1.4 : 0); // a few heavy discounters
      const tenure = expo(900);
      const term = hire + tenure < END ? Math.round(hire + tenure) : null;
      const title = skill > 1.35 && (term === null || term - hire > 700) ? 'Senior Sales Associate' : 'Sales Associate';
      addEmp(pick(m ? MALE : FEMALE), surname(m), title, st.id, mgr.id, hire, term, skill, discBias);
      if (term === null) break;
      hire = term + randint(14, 45); if (hire > END) break;
    }
  }
}
function sellerAt(storeId, day) {
  const act = employees.filter(e => e.storeId === storeId && e.hire <= day && (e.term === null || e.term >= day) && e.title !== 'Head of Retail');
  return pickW(act, act.map(e => e.title === 'Store Manager' ? 0.35 : e.skill));
}

// ---------- seasonality ----------
const MONTH_W = [0, 0.82, 0.78, 1.08, 0.92, 0.96, 1.0, 1.04, 1.02, 0.98, 0.97, 1.32, 1.48];
function lastFridayOfNovember(y) { let d = D(`${y}-12-01`) - 1; while (new Date(d * DAY).getUTCDay() !== 5) d--; return d; }
const BF = { 2023: lastFridayOfNovember(2023), 2024: lastFridayOfNovember(2024), 2025: lastFridayOfNovember(2025) };
function campaign(day) {
  const y = yearOf(day), m = monthOf(day), dd = domOf(day);
  if (day >= BF[y] - 2 && day <= BF[y] + 3) return 'BLACK_FRIDAY';
  if (m === 12 && dd >= 18) return 'NEW_YEAR';
  if (m === 3 && dd >= 12 && dd <= 22) return 'NOVRUZ';
  if ((m === 8 && dd >= 20) || (m === 9 && dd <= 10)) return 'BACK_TO_SCHOOL';
  return null;
}
const DOW_W = [1.15, 0.92, 0.92, 0.94, 0.96, 1.05, 1.25]; // Sun..Sat
function dayWeight(day) {
  const c = campaign(day);
  const cw = c === 'BLACK_FRIDAY' ? 2.4 : c === 'NEW_YEAR' ? 1.5 : c === 'NOVRUZ' ? 1.45 : c === 'BACK_TO_SCHOOL' ? 1.15 : 1;
  return MONTH_W[monthOf(day)] * DOW_W[new Date(day * DAY).getUTCDay()] * cw;
}

// ---------- customers ----------
const customers = [];
function newCustomer(signup, isOld, dormant = false) {
  const business = rnd() < 0.05;
  const male = rnd() < 0.53;
  const city = pickW(CITIES.map(c => c[0]), CITIES.map(c => c[2]));
  const age = Math.max(18, Math.min(75, Math.round(36 + gauss() * 11)));
  const birth = signup - Math.round((age + rnd()) * 365.25);
  const c = {
    id: customers.length + 1, business, male, city, signup,
    first: pick(male ? MALE : FEMALE), last: surname(male),
    company: business ? companyName() : null,
    gender: business ? null : (rnd() < 0.025 ? null : (male ? 'M' : 'F')),
    birth: business || rnd() < 0.05 ? null : birth, age,
    rate: business ? gamma(1.6, 3.6 / 1.6) : gamma(1.1, 1.75 / 1.1),
    life: expo(business ? 1400 : 950),
    online: business ? 0.3 : age < 30 ? 0.55 : age < 45 ? 0.4 : 0.22,
    appAdopt: null, neverBuys: dormant || (!isOld && rnd() < 0.13)
  };
  // customers still active on 1 Jan 2023: exponential lifetime is memoryless, so the
  // remaining lifetime from 1 Jan 2023 has the same distribution as a new one
  c.activeUntil = isOld ? START + c.life : c.signup + c.life;
  if (!business && rnd() < (age < 35 ? 0.75 : age < 50 ? 0.5 : 0.25)) c.appAdopt = D('2023-06-15') + Math.round(expo(260));
  customers.push(c); return c;
}
// existing base on 1 Jan 2023: active customers + registered customers who no longer buy
for (let i = 0; i < 5200; i++) newCustomer(D('2018-01-01') + randint(0, D('2022-12-31') - D('2018-01-01')), true);
for (let i = 0; i < 1800; i++) newCustomer(D('2018-01-01') + randint(0, D('2022-06-30') - D('2018-01-01')), true, true);
const NEW_PER_YEAR = { 2023: 2300, 2024: 2750, 2025: 3150 };
for (const y of [2023, 2024, 2025]) {
  const s = D(`${y}-01-01`), e = D(`${y}-12-31`), days = [], w = [];
  for (let d = s; d <= e; d++) { days.push(d); w.push(dayWeight(d)); }
  for (let i = 0; i < NEW_PER_YEAR[y]; i++) newCustomer(pickW(days, w), false);
}
customers.sort((a, b) => a.signup - b.signup || a.id - b.id).forEach((c, i) => { c.id = i + 1; });

// ---------- product choice ----------
const CAT_W = { 'Electronics': 0.33, 'Home Appliances': 0.19, 'Furniture': 0.12, 'Office Supplies': 0.21, 'Sports & Outdoors': 0.15 };
function catWeights(day, c) {
  const m = monthOf(day), camp = campaign(day), w = Object.assign({}, CAT_W);
  if (c.business) { w['Office Supplies'] = 0.55; w['Furniture'] = 0.22; w['Electronics'] = 0.18; w['Home Appliances'] = 0.04; w['Sports & Outdoors'] = 0.01; }
  if (camp === 'NOVRUZ') { w['Furniture'] *= 1.6; w['Home Appliances'] *= 1.3; }
  if (camp === 'BLACK_FRIDAY' || camp === 'NEW_YEAR') w['Electronics'] *= 1.35;
  if (camp === 'BACK_TO_SCHOOL') w['Office Supplies'] *= 1.5;
  if (m >= 4 && m <= 8) w['Sports & Outdoors'] *= 1.35;
  return w;
}
function productWeight(p, day) {
  if (day < p.launch || (p.disc !== null && day > p.disc)) return 0;
  const y = yearOf(day), m = monthOf(day);
  let w = p.pop * p.trend[y - 2023];
  if ((p.sku === 'EL-MP-001' || p.sku === 'EL-MP-002') && day >= D('2025-03-01')) w *= 0.3;   // replaced by Nova X2
  if (p.sku === 'EL-AV-008' && day >= D('2024-09-01')) w *= 0.35;                              // replaced by Earbuds Pro 2
  if (day - p.launch < 60) w *= 1.4;                                                           // launch buzz
  if (p.sku === 'HA-CC-017') w *= [0, 0.3, 0.3, 0.6, 1.1, 2.6, 3.4, 3.0, 1.3, 0.4, 0.2, 0.2, 0.3][m];
  if (p.sku === 'HA-CC-018') w *= [0, 2.6, 2.0, 1.0, 0.3, 0.05, 0.02, 0.02, 0.1, 0.6, 1.8, 2.6, 2.8][m];
  return w;
}
function chooseProduct(day, c, cat) {
  const cands = products.filter(p => p.cat === cat);
  const w = cands.map(p => productWeight(p, day) * (c.business && p.sub === 'Paper & Stationery' ? 2 : 1));
  if (w.every(x => x === 0)) return null;
  return pickW(cands, w);
}
const ACCESSORY_FOR = { 'Mobile Phones': ['EL-AC-013', 'EL-AC-012', 'EL-AC-011'], 'Computers': ['EL-AC-012', 'EL-AC-011'], 'Printing': ['OS-PR-037', 'OS-PS-032'] };

// ---------- discounts ----------
const DISC = [0, 0.05, 0.10, 0.15, 0.20, 0.25, 0.30];
function discount(channel, camp, emp, cat) {
  let w;
  switch (channel) {
    case 'In-Store': w = [0.58, 0.19, 0.13, 0.06, 0.03, 0.01, 0.0]; break;
    case 'Website': w = [0.40, 0.25, 0.18, 0.11, 0.04, 0.015, 0.005]; break;
    case 'Mobile App': w = [0.25, 0.28, 0.27, 0.13, 0.05, 0.015, 0.005]; break;
    default: w = [0.18, 0.16, 0.20, 0.20, 0.14, 0.08, 0.04];
  }
  if (camp === 'BLACK_FRIDAY') w = [0.06, 0.08, 0.16, 0.22, 0.24, 0.16, 0.08];
  else if (camp) w = w.map((x, i) => x * (1 + i * 0.25));
  if (emp && emp.discBias) w = w.map((x, i) => x * Math.exp(emp.discBias * (i - 1.5) * 0.35));
  if (cat === 'Office Supplies') w = w.map((x, i) => i > 3 ? x * 0.3 : x);
  return pickW(DISC, w);
}

// ---------- orders ----------
const orders = [];
function channelFor(c, day) {
  const y = yearOf(day);
  let pOnline = c.online + (y - 2023) * 0.04;
  if (c.city === 'Shirvan' && day < D('2024-09-01')) pOnline += 0.25;
  if (c.city === 'Khirdalan' && day < D('2024-04-15')) pOnline += 0.1;
  if (rnd() >= Math.min(0.9, pOnline)) return 'In-Store';
  const appOk = day >= D('2023-06-15') && c.appAdopt !== null && day >= c.appAdopt;
  if (appOk && rnd() < 0.72) return 'Mobile App';
  return pickW(['Website', 'Marketplace'], c.business ? [0.9, 0.1] : [0.62, 0.38]);
}
function makeOrder(c, day) {
  const channel = channelFor(c, day);
  const store = channel === 'In-Store' ? physicalStoreFor(c.city, day) : storeByChannel(channel);
  const emp = channel === 'In-Store' ? sellerAt(store.id, day) : null;
  const camp = campaign(day), y = yearOf(day);
  const skill = emp ? emp.skill : 1;
  let nLines = pickW([1, 2, 3, 4], c.business ? [0.35, 0.33, 0.2, 0.12] : [0.62, 0.25, 0.09, 0.04]);
  if (emp && rnd() < 0.12 * (skill - 0.8)) nLines++;
  const lines = [], used = new Set();
  const cw = catWeights(day, c);
  for (let k = 0; k < nLines; k++) {
    const cat = pickW(Object.keys(cw), Object.values(cw));
    const p = chooseProduct(day, c, cat);
    if (!p || used.has(p.id)) continue;
    used.add(p.id); lines.push(p);
  }
  if (!lines.length) return;
  // accessory attach (better sellers attach more)
  for (const p of lines.slice()) {
    const acc = ACCESSORY_FOR[p.sub];
    if (acc && rnd() < 0.3 * skill) {
      const accSku = pick(acc);
      const ap = products.find(x => x.sku === accSku);
      if (!used.has(ap.id) && productWeight(ap, day) > 0) { used.add(ap.id); lines.push(ap); }
    }
  }
  const items = lines.map(p => {
    const { price, cost } = priceIn(p, y);
    let q;
    if (price >= 700) q = 1;
    else if (price >= 100) q = 1 + pickW([0, 1, 2], [0.8, 0.15, 0.05]);
    else q = 1 + pickW([0, 1, 2, 3, 4], [0.45, 0.25, 0.13, 0.1, 0.07]);
    if (c.business && p.cat === 'Office Supplies') q = q * randint(2, 6);
    if (c.business && p.sub === 'Office Furniture') q = randint(2, 5);
    return { product: p, qty: q, price, cost, disc: discount(channel, camp, emp, p.cat) };
  });
  const total = round2(items.reduce((s, it) => s + it.qty * it.price * (1 - it.disc), 0));
  let pCancel = 0.022 + (channel === 'Marketplace' ? 0.02 : 0) + (channel === 'Website' ? 0.012 : 0);
  orders.push({ c, day, channel, store, emp, items, total, pCancel });
}
for (const c of customers) {
  if (c.neverBuys) continue;
  let from = Math.max(c.signup, START);
  const until = Math.min(c.activeUntil, END);
  if (c.signup >= START) {             // first purchase soon after sign-up
    const first = c.signup + Math.round(expo(4));
    if (first <= END) makeOrder(c, first);
    from = first + 1;
  }
  for (let d = from; d <= until; d++) {
    let r = c.rate / 365 * dayWeight(d) / 1.04;
    if (c.city === 'Guba') r *= [1, 0.8, 0.62][yearOf(d) - 2023];          // competitor opened in 2024
    if (c.city === 'Nakhchivan') r *= [1, 0.94, 0.88][yearOf(d) - 2023];
    if (rnd() < r) makeOrder(c, d);
  }
}
orders.sort((a, b) => a.day - b.day || a.c.id - b.c.id);

// ---------- statuses, payments, returns ----------
const outOrders = [], outItems = [], outPay = [], outRet = [];
let itemSeq = 0, payId = 0, retId = 0;
const RET_RATE = { 'Electronics': 0.045, 'Home Appliances': 0.035, 'Furniture': 0.08, 'Office Supplies': 0.012, 'Sports & Outdoors': 0.035 };
const RET_REASONS = {
  'Electronics': [['Defective', 0.4], ['Changed mind', 0.3], ['Not as described', 0.2], ['Wrong item', 0.1]],
  'Home Appliances': [['Defective', 0.45], ['Damaged in delivery', 0.3], ['Changed mind', 0.15], ['Wrong item', 0.1]],
  'Furniture': [['Damaged in delivery', 0.45], ['Not as described', 0.3], ['Changed mind', 0.2], ['Wrong item', 0.05]],
  'Office Supplies': [['Wrong item', 0.5], ['Changed mind', 0.3], ['Defective', 0.2]],
  'Sports & Outdoors': [['Changed mind', 0.45], ['Defective', 0.3], ['Wrong item', 0.25]]};
orders.forEach((o, idx) => {
  o.id = 100001 + idx;
  // payment method decided first: cash on delivery orders are cancelled more often
  let method, months = null;
  const big = o.total > 700;
  switch (o.channel) {
    case 'In-Store': method = pickW(['Cash', 'Debit Card', 'Credit Card', 'Installment Card'], big ? [0.12, 0.25, 0.25, 0.38] : [0.42, 0.38, 0.17, 0.03]); break;
    case 'Mobile App': method = pickW(['Debit Card', 'Credit Card', 'Installment Card', 'Mobile Wallet', 'Cash on Delivery'], big ? [0.25, 0.3, 0.4, 0.03, 0.02] : [0.38, 0.17, 0.03, 0.27, 0.15]); break;
    case 'Marketplace': method = pickW(['Debit Card', 'Credit Card', 'Installment Card', 'Cash on Delivery'], big ? [0.35, 0.3, 0.35, 0.0] : [0.45, 0.3, 0.1, 0.15]); break;
    default: method = pickW(['Debit Card', 'Credit Card', 'Installment Card', 'Mobile Wallet', 'Cash on Delivery'], big ? [0.25, 0.3, 0.4, 0.0, 0.05] : [0.42, 0.2, 0.04, 0.12, 0.22]);
  }
  if (o.c.business && rnd() < 0.55) method = 'Bank Transfer';
  if (method === 'Installment Card') months = pickW([3, 6, 12, 18], o.total > 1500 ? [0.15, 0.3, 0.4, 0.15] : [0.45, 0.35, 0.2, 0]);
  const cancelled = rnd() < o.pCancel + (method === 'Cash on Delivery' ? 0.07 : 0);
  outOrders.push([o.id, o.c.id, o.store.id, o.emp ? o.emp.id : '', iso(o.day), cancelled ? 'CANCELLED' : 'COMPLETED']);
  o.items.forEach((it, li) => {
    it.id = ++itemSeq;
    outItems.push([it.id, o.id, li + 1, it.product.id, it.qty, it.price.toFixed(2), it.disc.toFixed(2), it.cost.toFixed(2)]);
    if (cancelled) return;
    let pr = RET_RATE[it.product.cat] * (o.channel === 'Marketplace' ? 1.9 : o.channel === 'In-Store' ? 0.85 : 1.1);
    if (it.disc >= 0.25) pr *= 1.3;
    if (rnd() < pr) {
      const rday = o.day + 1 + Math.round(expo(6));
      if (rday > END || rday > o.day + 30) return;
      const reasons = RET_REASONS[it.product.cat];
      const qr = it.qty > 1 && rnd() < 0.4 ? randint(1, it.qty - 1) : it.qty;
      outRet.push([++retId, it.id, iso(rday), qr, pickW(reasons.map(r => r[0]), reasons.map(r => r[1])), round2(qr * it.price * (1 - it.disc)).toFixed(2)]);
    }
  });
  if (cancelled) return;
  const payDay = method === 'Cash on Delivery' ? o.day + randint(1, 4) : method === 'Bank Transfer' ? o.day + randint(0, 10) : o.day;
  if (o.total > 300 && method !== 'Bank Transfer' && rnd() < 0.05) {
    const gift = pick([50, 100, 150]);
    outPay.push([++payId, o.id, iso(o.day), 'Gift Card', gift.toFixed(2), '']);
    outPay.push([++payId, o.id, iso(Math.min(payDay, END)), method, round2(o.total - gift).toFixed(2), months ?? '']);
  } else outPay.push([++payId, o.id, iso(Math.min(payDay, END)), method, o.total.toFixed(2), months ?? '']);
});

// ---------- targets: prior-year actual x growth goal ----------
const actual = {}; // store|yyyy-mm -> net revenue (completed)
outOrders.forEach((o, i) => {
  if (o[5] !== 'COMPLETED') return;
  const k = `${o[2]}|${o[4].slice(0, 7)}`;
  actual[k] = (actual[k] || 0) + orders[i].total;
});
const GOAL = { 2024: 1.10, 2025: 1.12 };
const COMPARABLE = { Khirdalan: 'Sumgait Center', Shirvan: 'Lankaran' };
const targets = [];
for (const st of stores) {
  for (const y of [2024, 2025]) {
    for (let m = 1; m <= 12; m++) {
      const mm = String(m).padStart(2, '0');
      if (st.open > D(`${y}-${mm}-28`)) continue;                     // not open yet
      const prev = actual[`${st.id}|${y - 1}-${mm}`] || 0;
      let base;
      const fullPrev = st.open <= D(`${y - 1}-${mm}-01`);
      if (fullPrev && prev > 0) base = prev;
      else if (st.open < D(`${y - 1}-10-01`)) {                      // run-rate of Q4 prior year, seasonally adjusted
        const q4 = [10, 11, 12].reduce((s, q) => s + (actual[`${st.id}|${y - 1}-${q}`] || 0), 0) / 3;
        base = q4 / ((MONTH_W[10] + MONTH_W[11] + MONTH_W[12]) / 3) * MONTH_W[m];
      } else {                                                          // new store: 60% of a comparable store
        const comp = stores.find(s => s.name === COMPARABLE[st.name]);
        base = 0.6 * (actual[`${comp.id}|${y - 1}-${mm}`] || 0);
        if (st.open > D(`${y}-${mm}-01`)) base *= 0.5;                  // partial opening month
      }
      targets.push([st.id, `${y}-${mm}-01`, (Math.round(base * GOAL[y] / 100) * 100).toFixed(2)]);
    }
  }
}

// ---------- write CSV ----------
const outDir = path.join(__dirname, '..');
function q(v) { if (v === null || v === undefined) return ''; const s = String(v); return /[",\n]/.test(s) ? '"' + s.replace(/"/g, '""') + '"' : s; }
function write(name, header, rows) {
  fs.writeFileSync(path.join(outDir, name), [header.join(','), ...rows.map(r => r.map(q).join(','))].join('\n') + '\n', 'utf8');
  console.log(`${name.padEnd(20)} ${String(rows.length).padStart(7)} rows`);
}
write('regions.csv', ['region_id', 'region_name'], REGIONS.map((r, i) => [i + 1, r]));
write('cities.csv', ['city_id', 'city_name', 'region_id'], CITIES.map((c, i) => [i + 1, c[0], REGIONS.indexOf(c[1]) + 1]));
write('categories.csv', ['category_id', 'category_name'], CATEGORIES.map((c, i) => [i + 1, c]));
write('subcategories.csv', ['subcategory_id', 'category_id', 'subcategory_name'], SUBCATS.map((s, i) => [i + 1, CATEGORIES.indexOf(s[1]) + 1, s[0]]));
write('products.csv', ['product_id', 'sku', 'product_name', 'subcategory_id', 'list_price', 'unit_cost', 'launch_date', 'discontinued_date'],
  products.map(p => [p.id, p.sku, p.name, subId(p.sub), p.price.toFixed(2), p.cost.toFixed(2), iso(p.launch), p.disc ? iso(p.disc) : '']));
write('stores.csv', ['store_id', 'store_name', 'store_type', 'sales_channel', 'city_id', 'open_date', 'close_date', 'floor_area_sqm'],
  stores.map(s => [s.id, s.name, s.type, s.channel, s.city ? cityId(s.city) : '', iso(s.open), s.close ? iso(s.close) : '', s.area ?? '']));
write('employees.csv', ['employee_id', 'first_name', 'last_name', 'job_title', 'store_id', 'manager_id', 'hire_date', 'termination_date'],
  employees.map(e => [e.id, e.first, e.last, e.title, e.storeId ?? '', e.managerId ?? '', iso(e.hire), e.term ? iso(e.term) : '']));
write('customers.csv', ['customer_id', 'first_name', 'last_name', 'company_name', 'gender', 'birth_date', 'city_id', 'customer_segment', 'signup_date'],
  customers.map(c => [c.id, c.first, c.last, c.company, c.gender, c.birth !== null ? iso(c.birth) : '', cityId(c.city), c.business ? 'Business' : 'Retail', iso(c.signup)]));
write('orders.csv', ['order_id', 'customer_id', 'store_id', 'employee_id', 'order_date', 'order_status'], outOrders);
write('order_items.csv', ['order_item_id', 'order_id', 'line_number', 'product_id', 'quantity', 'unit_price', 'discount_pct', 'unit_cost'], outItems);
write('payments.csv', ['payment_id', 'order_id', 'payment_date', 'payment_method', 'amount', 'installment_months'], outPay);
write('product_returns.csv', ['return_id', 'order_item_id', 'return_date', 'quantity_returned', 'return_reason', 'refund_amount'], outRet);
write('sales_targets.csv', ['store_id', 'target_month', 'revenue_target'], targets);
