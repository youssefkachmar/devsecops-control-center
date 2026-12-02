'use strict';
const $ = id => document.getElementById(id);
const key = 'dsoc-inventory-v1';
let products = [], initial = [];
function save(){localStorage.setItem(key, JSON.stringify(products)); render();}
function render(){
  $('products').textContent = products.length;
  $('units').textContent = products.reduce((n,p)=>n+p.stock,0);
  $('low').textContent = products.filter(p=>p.stock<5).length;
  const search = $('search').value.toLowerCase();
  $('rows').replaceChildren();
  for(const p of products.filter(p=>`${p.sku} ${p.name} ${p.category}`.toLowerCase().includes(search))){
    const row = document.createElement('tr');
    for(const value of [p.sku,p.name,p.category,p.stock]){const cell = row.insertCell();cell.textContent=value;}
    const status = document.createElement('span');status.className='status'+(p.stock===0?' empty':p.stock<5?' low':'');status.textContent=p.stock===0?'Out of stock':p.stock<5?'Low stock':'In stock';row.insertCell().append(status);
    const adjust = row.insertCell();for(const delta of [-1,1]){const b=document.createElement('button');b.className='adjust';b.textContent=delta===1?'+':'−';b.setAttribute('aria-label',`${delta===1?'Increase':'Decrease'} stock for ${p.sku}`);b.addEventListener('click',()=>{p.stock=Math.max(0,Math.min(1000000,p.stock+delta));save();});adjust.append(b);} $('rows').append(row);
  }
}
$('search').addEventListener('input',render);
$('reset').addEventListener('click',()=>{products=structuredClone(initial);save();$('message').textContent='Demo inventory reset.';});
$('add').addEventListener('submit',e=>{e.preventDefault();const f=new FormData(e.target);const p={sku:f.get('sku').trim(),name:f.get('name').trim(),category:f.get('category').trim(),stock:Number(f.get('stock'))};if(!p.sku||!p.name||!p.category||products.some(x=>x.sku.toLowerCase()===p.sku.toLowerCase())){$('message').textContent='Enter a unique SKU and valid product details.';return;}products.push(p);save();e.target.reset();$('message').textContent='Product added.';});
(async()=>{try{const r=await fetch('/api/products');if(!r.ok)throw Error('API unavailable');initial=await r.json();let stored;try{stored=JSON.parse(localStorage.getItem(key));}catch{}products=Array.isArray(stored)?stored:structuredClone(initial);render();}catch{$('message').textContent='Unable to load inventory.';}})();
