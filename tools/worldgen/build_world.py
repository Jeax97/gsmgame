#!/usr/bin/env python3
"""
Pipeline dati mondo reale per Frequenza (strumento di sviluppo, NON parte del gioco).

Sorgenti (scaricate in DATA_RAW):
  - ETOPO 2022 v1, 30 arc-sec, surface elevation (NOAA NCEI)              -> rilievo terra + batimetria
  - GHSL GHS-POP R2023A, epoca 2020, 30 arc-sec, EPSG:4326 (JRC, CC-BY 4.0) -> popolazione
  - Natural Earth 10m admin-0 countries (public domain)                    -> paesi, confini
  - GeoNames cities1000 (CC-BY 4.0)                                        -> città

Output (in OUT, letto dal gioco):
  overview.png           7200x3600 RGBA: R,G = quota (uint16, +12000 m), B = pop log-enc, A = terra
  tiles/r_TX_TY.png      600x600 RGBA (stessa codifica) per ogni tassello 5x5 gradi con terre emerse
  tiles/d_TX_TY.bin      gzip: elev int16[600*600] | pop float32[600*600] | country uint16[600*600]
  countries.json, cities.json, borders.json

Griglia globale: 43200 x 21600 celle da 30" (≈ 0.93 km all'equatore).
gx = floor((lon + 180) * 120), gy = floor((90 - lat) * 120)
"""
import gzip
import json
import os
import sys
import zipfile

import numpy as np
import rasterio
from rasterio.features import rasterize
from rasterio.transform import from_origin
import netCDF4
import shapefile
from shapely.geometry import shape, mapping
from shapely.ops import unary_union
from PIL import Image

DATA_RAW = os.environ.get("DATA_RAW", "/home/user/data_raw")
OUT = os.environ.get("OUT", os.path.join(os.path.dirname(__file__), "..", "..", "data", "world"))
GW, GH = 43200, 21600
TILE = 600
TW, TH = GW // TILE, GH // TILE
ELEV_OFF = 12000
OV_F = 6  # fattore di riduzione per la panoramica

os.makedirs(os.path.join(OUT, "tiles"), exist_ok=True)


def log(*a):
    print(*a, flush=True)


def pop_enc(p):
    return np.clip(np.round(np.log10(1.0 + np.maximum(p, 0)) * 50.0), 0, 255).astype(np.uint8)


def pack_rgba(elev, pop, land):
    e = np.clip(elev.astype(np.int32) + ELEV_OFF, 0, 65535).astype(np.uint16)
    rgba = np.zeros(elev.shape + (4,), np.uint8)
    rgba[..., 0] = (e >> 8).astype(np.uint8)
    rgba[..., 1] = (e & 255).astype(np.uint8)
    rgba[..., 2] = pop_enc(pop)
    rgba[..., 3] = np.where(land, 255, 0).astype(np.uint8)
    return rgba


# ------------------------------------------------------------------ paesi
def load_countries():
    zp = os.path.join(DATA_RAW, "ne_countries.zip")
    d = os.path.join(DATA_RAW, "ne_countries")
    if not os.path.isdir(d):
        zipfile.ZipFile(zp).extractall(d)
    shp = [f for f in os.listdir(d) if f.endswith(".shp")][0]
    r = shapefile.Reader(os.path.join(d, shp), encoding="utf-8")
    fields = [f[0] for f in r.fields[1:]]
    countries = []
    for i, sr in enumerate(r.shapeRecords()):
        rec = dict(zip(fields, sr.record))
        geom = shape(sr.shape.__geo_interface__)
        iso = rec.get("ISO_A2_EH") or rec.get("ISO_A2")
        if iso in (None, "-99", ""):
            iso = rec.get("ADM0_A3", "")[:2]
        countries.append({
            "id": i + 1,
            "iso2": iso,
            "iso3": rec.get("ADM0_A3", ""),
            "name": rec.get("NAME_IT") or rec.get("NAME"),
            "name_en": rec.get("NAME"),
            "continent": rec.get("CONTINENT"),
            "region": rec.get("SUBREGION"),
            "pop_est": float(rec.get("POP_EST") or 0),
            "gdp_md": float(rec.get("GDP_MD") or 0),
            "income": rec.get("INCOME_GRP", ""),
            "economy": rec.get("ECONOMY", ""),
            "label": [float(rec.get("LABEL_X") or geom.centroid.x), float(rec.get("LABEL_Y") or geom.centroid.y)],
            "bbox": [round(v, 3) for v in geom.bounds],
            "_geom": geom,
        })
    log("paesi:", len(countries))
    return countries


def country_raster_band(countries, row0, rows):
    """Rasterizza gli id paese per una fascia di righe della griglia globale."""
    lat_top = 90.0 - row0 / 120.0
    tr = from_origin(-180.0, lat_top, 1 / 120.0, 1 / 120.0)
    lat_bot = lat_top - rows / 120.0
    shapes = []
    for c in countries:
        b = c["bbox"]
        if b[3] < lat_bot or b[1] > lat_top:
            continue
        shapes.append((mapping(c["_geom"]), c["id"]))
    if not shapes:
        return np.zeros((rows, GW), np.uint16)
    return rasterize(shapes, out_shape=(rows, GW), transform=tr, fill=0, dtype="uint16", all_touched=False)


# ------------------------------------------------------------------ rilievo e popolazione
class Elev:
    def __init__(self):
        self.ds = netCDF4.Dataset(os.path.join(DATA_RAW, "etopo30.nc"))
        self.z = self.ds.variables["z"]
        lat = self.ds.variables["lat"][:]
        self.ascending = lat[0] < lat[-1]
        log("ETOPO shape", self.z.shape, "lat asc", self.ascending, lat[0], lat[-1])

    def band(self, row0, rows):
        # righe dal nord
        if self.ascending:
            a = GH - (row0 + rows)
            b = GH - row0
            return np.flipud(np.asarray(self.z[a:b, :], dtype=np.float32))
        return np.asarray(self.z[row0:row0 + rows, :], dtype=np.float32)


class Pop:
    def __init__(self):
        zp = os.path.join(DATA_RAW, "ghsl30.zip")
        d = os.path.join(DATA_RAW, "ghsl30")
        if not os.path.isdir(d):
            zipfile.ZipFile(zp).extractall(d)
        tif = [f for f in os.listdir(d) if f.endswith(".tif")][0]
        self.ds = rasterio.open(os.path.join(d, tif))
        t = self.ds.transform
        log("GHSL", self.ds.width, self.ds.height, t)
        # offset in celle rispetto alla griglia globale
        self.col_off = int(round((t.c + 180.0) * 120.0))
        self.row_off = int(round((90.0 - t.f) * 120.0))
        log("GHSL offset col,row", self.col_off, self.row_off)

    def band(self, row0, rows):
        out = np.zeros((rows, GW), np.float32)
        r0 = row0 - self.row_off
        r1 = r0 + rows
        src0 = max(r0, 0)
        src1 = min(r1, self.ds.height)
        if src1 <= src0:
            return out
        win = rasterio.windows.Window(0, src0, self.ds.width, src1 - src0)
        a = self.ds.read(1, window=win).astype(np.float32)
        a[a < 0] = 0
        # allinea le colonne alla griglia globale (GHSL ha una colonna di bordo)
        s0 = max(-self.col_off, 0)
        d0 = max(self.col_off, 0)
        n = min(a.shape[1] - s0, GW - d0)
        out[src0 - r0:src1 - r0, d0:d0 + n] = a[:, s0:s0 + n]
        return out


# ------------------------------------------------------------------ città
def _ne_italian_names():
    d = os.path.join(DATA_RAW, "ne_places")
    if not os.path.isdir(d):
        zipfile.ZipFile(os.path.join(DATA_RAW, "ne_places.zip")).extractall(d)
    shp = [f for f in os.listdir(d) if f.endswith(".shp")][0]
    r = shapefile.Reader(os.path.join(d, shp), encoding="utf-8")
    fields = [f[0] for f in r.fields[1:]]
    out = {}
    for rec in r.records():
        rd = dict(zip(fields, rec))
        gid = int(rd.get("GEONAMESID") or 0)
        nm = rd.get("NAME_IT") or ""
        if gid > 0 and nm:
            out[gid] = nm
    return out


def build_cities(countries):
    it_names = _ne_italian_names()
    zp = os.path.join(DATA_RAW, "cities1000.zip")
    z = zipfile.ZipFile(zp)
    rows = z.read("cities1000.txt").decode("utf-8").splitlines()
    out = []
    renamed = 0
    for line in rows:
        f = line.split("\t")
        try:
            pop = int(f[14] or 0)
        except ValueError:
            continue
        fc = f[7]
        if pop < 15000 and fc != "PPLC":
            continue
        name = f[1]
        gid = int(f[0])
        rec = {}
        if gid in it_names and it_names[gid] != name:
            rec["en"] = name          # nome internazionale, usato con l'interfaccia in inglese
            name = it_names[gid]
            renamed += 1
        rec.update({"n": name, "lat": round(float(f[4]), 4), "lon": round(float(f[5]), 4), "p": pop, "cc": f[8],
                    "cap": 2 if fc == "PPLC" else (1 if fc in ("PPLA",) else 0)})
        out.append(rec)
    out.sort(key=lambda c: -c["p"])
    log("città:", len(out), "con nome italiano:", renamed)
    with open(os.path.join(OUT, "cities.json"), "w", encoding="utf-8") as fp:
        json.dump(out, fp, ensure_ascii=False, separators=(",", ":"))


def _flat(coords):
    return [round(float(v), 3) for v in np.asarray(coords).reshape(-1)]


def build_borders(countries):
    """lines0/lines1: confini terrestri tra stati (due dettagli). outline: contorni paese per evidenziazione."""
    out = {"lod0": [], "lod1": [], "outline": []}
    d = os.path.join(DATA_RAW, "ne_blines")
    if not os.path.isdir(d):
        zipfile.ZipFile(os.path.join(DATA_RAW, "ne_blines.zip")).extractall(d)
    shp = [f for f in os.listdir(d) if f.endswith(".shp")][0]
    r = shapefile.Reader(os.path.join(d, shp), encoding="utf-8")
    for sr in r.shapes():
        g = shape(sr.__geo_interface__)
        lines = [g] if g.geom_type == "LineString" else list(g.geoms)
        for ln in lines:
            for key, tol in (("lod0", 0.08), ("lod1", 0.008)):
                ls = ln.simplify(tol, preserve_topology=False)
                if len(ls.coords) >= 2:
                    out[key].append({"c": 0, "pts": _flat(ls.coords)})
    for c in countries:
        gs = c["_geom"].simplify(0.02, preserve_topology=True)
        polys = [gs] if gs.geom_type == "Polygon" else list(getattr(gs, "geoms", []))
        for p in polys:
            if not p.is_empty and p.length > 0.05:
                out["outline"].append({"c": c["id"], "pts": _flat(p.exterior.coords)})
    with open(os.path.join(OUT, "borders.json"), "w") as fp:
        json.dump(out, fp, separators=(",", ":"))
    log("confini: lod0", len(out["lod0"]), "lod1", len(out["lod1"]), "outline", len(out["outline"]))


# ------------------------------------------------------------------ main
def main():
    countries = load_countries()
    if "--meta-only" not in sys.argv:
        elev = Elev()
        pop = Pop()
        ov = np.zeros((GH // OV_F, GW // OV_F, 4), np.uint8)
        stats = {c["id"]: {"pop": 0.0, "cells": 0} for c in countries}
        n_tiles = 0
        for ty in range(TH):
            row0 = ty * TILE
            e = elev.band(row0, TILE)
            p = pop.band(row0, TILE)
            cid = country_raster_band(countries, row0, TILE)
            land = (cid > 0) | (e > 0)
            # statistiche per paese
            ids, inv = np.unique(cid, return_inverse=True)
            sums = np.bincount(inv.reshape(-1), weights=p.reshape(-1))
            cnts = np.bincount(inv.reshape(-1))
            for k, i in enumerate(ids):
                if i > 0:
                    stats[int(i)]["pop"] += float(sums[k])
                    stats[int(i)]["cells"] += int(cnts[k])
            # panoramica
            eo = e.reshape(TILE // OV_F, OV_F, GW // OV_F, OV_F).mean(axis=(1, 3))
            po = p.reshape(TILE // OV_F, OV_F, GW // OV_F, OV_F).mean(axis=(1, 3))
            lo = land.reshape(TILE // OV_F, OV_F, GW // OV_F, OV_F).mean(axis=(1, 3)) > 0.5
            ov[row0 // OV_F:(row0 + TILE) // OV_F] = pack_rgba(eo, po, lo)
            # tasselli
            for tx in range(TW):
                c0 = tx * TILE
                tl = land[:, c0:c0 + TILE]
                if not tl.any():
                    continue
                te = e[:, c0:c0 + TILE]
                tp = p[:, c0:c0 + TILE]
                tc = cid[:, c0:c0 + TILE]
                Image.fromarray(pack_rgba(te, tp, tl), "RGBA").save(
                    os.path.join(OUT, "tiles", "r_%d_%d.png" % (tx, ty)), optimize=False, compress_level=6)
                ei = np.clip(np.round(te), -11000, 9000).astype("<i2")
                ei[~tl] = (np.round(ei[~tl] / 25.0) * 25).astype("<i2")  # batimetria quantizzata: comprime meglio
                blob = ei.tobytes() + tp.astype("<f4").tobytes() + tc.astype("<u2").tobytes()
                with open(os.path.join(OUT, "tiles", "d_%d_%d.bin" % (tx, ty)), "wb") as fp:
                    fp.write(gzip.compress(blob, 6))
                n_tiles += 1
            log("fascia %d/%d  tasselli %d" % (ty + 1, TH, n_tiles))
        Image.fromarray(ov, "RGBA").save(os.path.join(OUT, "overview.png"))
        for c in countries:
            c["pop_ghsl"] = round(stats[c["id"]]["pop"])
            c["cells"] = stats[c["id"]]["cells"]
    else:
        prev = os.path.join(OUT, "countries.json")
        if os.path.exists(prev):
            old = {c["id"]: c for c in json.load(open(prev, encoding="utf-8"))}
            for c in countries:
                c["pop_ghsl"] = old.get(c["id"], {}).get("pop_ghsl", 0)
                c["cells"] = old.get(c["id"], {}).get("cells", 0)
    meta = []
    for c in countries:
        d = {k: v for k, v in c.items() if not k.startswith("_")}
        meta.append(d)
    with open(os.path.join(OUT, "countries.json"), "w", encoding="utf-8") as fp:
        json.dump(meta, fp, ensure_ascii=False, separators=(",", ":"))
    build_borders(countries)
    build_cities(countries)
    log("fatto ->", os.path.abspath(OUT))


if __name__ == "__main__":
    main()
