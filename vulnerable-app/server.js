'use strict';
const http = require('node:http');
const fs = require('node:fs');
const path = require('node:path');
const _ = require('lodash');
const inventory = _.sortBy([
  {sku:'IT-001', name:'Network switch', category:'Networking', stock:18},
  {sku:'IT-002', name:'USB-C adapter', category:'Accessories', stock:32},
  {sku:'IT-003', name:'Wireless access point', category:'Networking', stock:4},
  {sku:'IT-004', name:'SSD 1 TB', category:'Storage', stock:12},
  {sku:'IT-005', name:'Ethernet cable', category:'Networking', stock:0}
], 'sku');
const routes = {'/':['index.html','text/html; charset=utf-8'],'/style.css':['style.css','text/css; charset=utf-8'],'/app.js':['app.js','text/javascript; charset=utf-8']};
http.createServer((req,res)=>{
  res.setHeader('X-Content-Type-Options','nosniff');
  res.setHeader('Content-Security-Policy',"default-src 'self'; object-src 'none'; frame-ancestors 'none'; base-uri 'none'");
  if(req.method !== 'GET'){res.writeHead(405).end();return;}
  if(req.url === '/health' || req.url === '/api/products'){
    res.writeHead(200,{'Content-Type':'application/json','Cache-Control':'no-store'}).end(JSON.stringify(req.url === '/health'?{status:'ok'}:inventory));return;
  }
  const route = routes[req.url];
  if(!route){res.writeHead(404).end('Not found');return;}
  res.writeHead(200,{'Content-Type':route[1]}).end(fs.readFileSync(path.join(__dirname,'public',route[0])));
}).listen(8080,'0.0.0.0',()=>console.log('Inventory lab listening on port 8080'));
