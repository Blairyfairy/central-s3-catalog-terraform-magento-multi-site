#!/usr/bin/env python3
import argparse, hashlib, json, random, re
from pathlib import Path
PREFIXES=["Maison","Atelier","House of","Studio","Galerie","Élan","Noire","Aurum","Vela","Lumière"]
ROOTS=["Aveline","Bellrose","Cavelle","Delaire","Esmond","Fioren","Gildane","Hollier","Isolde","Jovelle","Kestrel","Lorienne","Marcellin","Norelle","Orsina","Perrin","Quenby","Ravelle","Solenne","Tivoli"]
PALETTES=[("#17120F","#F4EEE6","#B68A55"),("#111827","#F8FAFC","#C6A15B"),("#241B2F","#F5F0FA","#B58CCB"),("#082F49","#F0F9FF","#D4A373"),("#1F2937","#FFF7ED","#9A6A4F")]
FONTS=["Cormorant Garamond","Playfair Display","DM Serif Display","Libre Baskerville","Montserrat"]
LAYOUTS=["editorial","minimal-grid","gallery","boutique","lookbook"]
def slug(s): return re.sub(r"[^a-z0-9]+","-",s.lower()).strip("-")
def main():
 p=argparse.ArgumentParser(); p.add_argument("--count",type=int,default=6); p.add_argument("--seed",default="luxury-fleet"); p.add_argument("--base-domain",default="example.com"); p.add_argument("--output",default="stores/generated.auto.tfvars.json"); a=p.parse_args()
 seed=int(hashlib.sha256(a.seed.encode()).hexdigest(),16); r=random.Random(seed); used=set(); stores={}
 while len(stores)<a.count:
  name=f"{r.choice(PREFIXES)} {r.choice(ROOTS)}"; key=slug(name)
  if key in used: continue
  used.add(key); primary,secondary,accent=r.choice(PALETTES)
  stores[key]={"name":name,"domain":f"{key}.{a.base_domain}","store_code":key.replace("-","_"),"desired_count":2,"cpu":1024,"memory":2048,"db_instance_class":"db.t4g.medium","cache_node_type":"cache.t4g.small","theme":{"primary":primary,"secondary":secondary,"accent":accent,"font":r.choice(FONTS),"layout":r.choice(LAYOUTS)}}
 out=Path(a.output); out.parent.mkdir(parents=True,exist_ok=True); out.write_text(json.dumps({"stores":stores},indent=2)+"\n")
 print(f"Wrote {len(stores)} deterministic stores to {out}")
if __name__=="__main__": main()
