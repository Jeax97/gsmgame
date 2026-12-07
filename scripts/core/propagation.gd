class_name Propagation
extends RefCounted
## Modelli di propagazione radio.
## - Okumura-Hata (150-1500 MHz) e COST-231 Hata (1500-2000 MHz), estesi oltre i 2 GHz con termine di spazio libero
## - correzioni per ambiente (urbano denso / urbano / suburbano / rurale)
## - diffrazione su orografia: singolo ostacolo dominante (knife-edge, ITU-R P.526)
## - perdite di clutter (vegetazione) e margini di fading / body loss

const RX_HEIGHT := 1.5
const FADE_MARGIN := 8.0
const BODY_LOSS := 3.0
const CABLE_LOSS := 2.0
const MIN_RX := -125.0


## Raggio massimo di calcolo in km.
static func radius_for(freq_mhz: float, site_type: String) -> int:
	var r := 35
	if freq_mhz >= 20000.0:
		r = 3
	elif freq_mhz >= 3000.0:
		r = 13
	elif freq_mhz >= 2400.0:
		r = 20
	elif freq_mhz >= 1500.0:
		r = 28
	if site_type == "small":
		r = mini(r, 5)
	elif site_type == "rooftop":
		r = mini(r, 24)
	return r


## Perdita di tratta Hata/COST-231 (dB). d_km distanza, hb altezza efficace BTS, env = clutter del ricevitore.
static func hata_loss(f: float, hb: float, d_km: float, env: int) -> float:
	var fc := clampf(f, 150.0, 2000.0)
	var lf := log(fc) / log(10.0)
	var lhb := log(hb) / log(10.0)
	var ld := log(maxf(d_km, 0.05)) / log(10.0)
	var hm := RX_HEIGHT
	var a_hm := 0.0
	var big_city := env == Defs.Clutter.DENSE
	if big_city:
		a_hm = 3.2 * pow(log(11.75 * hm) / log(10.0), 2.0) - 4.97
	else:
		a_hm = (1.1 * lf - 0.7) * hm - (1.56 * lf - 0.8)
	var L := 0.0
	if fc <= 1500.0:
		L = 69.55 + 26.16 * lf - 13.82 * lhb - a_hm + (44.9 - 6.55 * lhb) * ld
	else:
		var cm := 3.0 if big_city else 0.0
		L = 46.3 + 33.9 * lf - 13.82 * lhb - a_hm + (44.9 - 6.55 * lhb) * ld + cm
	# estensione oltre 2 GHz: scala come spazio libero
	if f > 2000.0:
		L += 20.0 * log(f / 2000.0) / log(10.0)
		if f > 10000.0:
			L += 0.12 * d_km * 1000.0 / 100.0 + 10.0  # assorbimento + perdite mmWave
	# correzioni ambientali
	match env:
		Defs.Clutter.SUBURBAN:
			L -= 2.0 * pow(log(fc / 28.0) / log(10.0), 2.0) + 5.4
		Defs.Clutter.RURAL, Defs.Clutter.FOREST:
			# rurale con vegetazione e piccoli centri: correzione suburbana attenuata
			L -= 2.0 * pow(log(fc / 28.0) / log(10.0), 2.0) + 5.4 + 4.0
		Defs.Clutter.WATER:
			# area aperta (mare, laghi)
			L -= 4.78 * lf * lf - 18.33 * lf + 40.94
	return L


## Parametro di Fresnel-Kirchhoff -> perdita di diffrazione J(v) in dB (ITU-R P.526 approx).
static func knife_edge_loss(v: float) -> float:
	if v <= -0.78:
		return 0.0
	return 6.9 + 20.0 * log(sqrt(pow(v - 0.1, 2.0) + 1.0) + v - 0.1) / log(10.0)


## Calcola il campo ricevuto (dBm, outdoor, al netto di margini) attorno a un sito sul terreno reale.
## Le celle sono di 30": larghezza kx km (dipende dalla latitudine) e altezza ky km.
## Il segnale è conteggiato solo nelle celle del paese di licenza (cid).
## Restituisce {x0, y0, w, h, data: PackedFloat32Array} in coordinate globali di cella.
static func compute_field_geo(geo: WorldData, gx: int, gy: int, cid: int, height_m: float, eirp_dbm: float, freq_mhz: float, site_type: String) -> Dictionary:
	var R_km := float(radius_for(freq_mhz, site_type))
	var ky := WorldData.KM_PER_CELL
	var kx := WorldData.cell_km_x(gy + 0.5)
	var rx_cells := int(ceil(R_km / kx))
	var ry_cells := int(ceil(R_km / ky))
	var x0 := gx - rx_cells
	var y0 := gy - ry_cells
	var fw := rx_cells * 2 + 1
	var fh := ry_cells * 2 + 1
	var win := geo.window(x0, y0, fw, fh)
	var elev: PackedFloat32Array = win["elev"]
	var clutter: PackedByteArray = win["clutter"]
	var country: PackedInt32Array = win["country"]
	var data := PackedFloat32Array()
	data.resize(fw * fh)
	data.fill(-999.0)
	var sx := rx_cells
	var sy := ry_cells
	var ground := maxf(elev[sy * fw + sx], 0.0)
	var tx_h := ground + height_m
	var lambda := 299.792458 / freq_mhz
	var R2 := R_km * R_km
	var clutter_loss := Defs.CLUTTER_LOSS
	for y in fh:
		var dyk := float(y - sy) * ky
		for x in fw:
			var i := y * fw + x
			if country[i] != cid:
				continue
			var dxk := float(x - sx) * kx
			var dd := dxk * dxk + dyk * dyk
			if dd > R2:
				continue
			var env := clutter[i]
			var d_km := maxf(sqrt(dd), 0.3)
			var rx_ground := maxf(elev[i], 0.0)
			var rx_h := rx_ground + RX_HEIGHT
			var hb := clampf(height_m + (ground - rx_ground) * 0.6, 10.0, 300.0)
			var L := hata_loss(freq_mhz, hb, d_km, env)
			var d_cells := maxf(absf(x - sx), absf(y - sy))
			if d_cells > 1.5:
				var steps := clampi(int(d_cells) if d_cells < 12.0 else int(d_cells * 0.5), 2, 24)
				var vmax := -9.0
				var d_m := d_km * 1000.0
				for st in range(1, steps):
					var t := float(st) / steps
					var px := int(sx + (x - sx) * t + 0.5)
					var py := int(sy + (y - sy) * t + 0.5)
					var obst := maxf(elev[py * fw + px], 0.0)
					var hgt := obst - (tx_h + (rx_h - tx_h) * t)
					if hgt > -60.0:
						var d1 := d_m * t
						var v := hgt * sqrt(2.0 * d_m / (lambda * d1 * (d_m - d1)))
						if v > vmax:
							vmax = v
				if vmax > -0.78:
					L += knife_edge_loss(vmax) * 0.7
			var rx: float = eirp_dbm - CABLE_LOSS - L - clutter_loss[env] - FADE_MARGIN - BODY_LOSS
			if rx > MIN_RX:
				data[i] = rx
	return {"x0": x0, "y0": y0, "w": fw, "h": fh, "data": data}
