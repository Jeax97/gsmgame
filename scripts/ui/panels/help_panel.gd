extends Control
## Guida: concetti tecnici ed economici del gioco.

var screen
var _v: VBoxContainer

const SECTIONS := [
	["Come si vince", [
		"La partita dura il numero di anni scelto all'inizio (oppure senza fine). Alla scadenza ricevi una valutazione basata sul rendimento annuo composto per l'azionista: valore d'impresa finale (EBITDA annuo × 7–10, più cassa, meno debito) più i dividendi distribuiti, rispetto al capitale iniziale.",
		"Voti: S oltre il 30% annuo, A oltre il 22%, B oltre il 15%, C oltre l'8%, D oltre il 2%. I dividendi (scheda Finanze) aumentano anche la fiducia del CdA.",
		"Perdi se il consiglio di amministrazione ti sfiducia (fiducia a zero) o se la società resta insolvente per 4 mesi.",
	]],
	["Spettro radio", [
		"Ogni tecnologia richiede frequenze. Le bande basse (700–900 MHz) propagano lontano e penetrano negli edifici: ideali per la copertura. Le bande alte (1800–3600 MHz) offrono più banda e quindi più capacità, ma le celle sono piccole.",
		"Lo spettro si compra in blocchi (es. 5 MHz FDD). Nuove bande vengono messe all'asta negli anni: i concorrenti si aggiudicano i blocchi che non prendi. Il refarming permette di riutilizzare lo spettro 2G per UMTS e LTE.",
	]],
	["Propagazione e copertura", [
		"Il segnale viene calcolato con il modello di Okumura-Hata sul terreno reale (ETOPO 2022), con perdite aggiuntive per bosco e canyon urbani. Le montagne generano ombre radio: un sito in valle copre poco.",
		"Soglie di servizio: GSM −104 dBm, UMTS −106, LTE −112 dBm all'aperto. All'interno degli edifici servono circa 14 dB in più. La copertura della popolazione usa la densità reale (GHSL 2020).",
	]],
	["Capacità GSM: TRX ed Erlang", [
		"Un TRX GSM occupa una portante da 200 kHz con 8 timeslot. Tolti i canali di segnalamento, ogni settore offre 8·TRX − 1 − (TRX/4) canali di traffico.",
		"Il traffico sostenibile si calcola con la formula di Erlang B al 2% di blocco: con 22 canali si servono circa 14,9 Erlang, con 46 circa 36,5 (efficienza di trunking). Un abbonato genera circa 25 mErlang nell'ora di punta.",
		"Il numero massimo di TRX per settore dipende dallo spettro: portanti disponibili diviso il fattore di riuso effettivo (circa 7 con frequency hopping), fino a 12.",
	]],
	["Capacità 3G / 4G / 5G", [
		"Le reti a pacchetto si dimensionano in Mbps: banda usata × efficienza spettrale × settori. L'efficienza migliora con gli anni: UMTS da 0,45 (2002) a 1,05 bit/s/Hz (HSPA+, 2013), LTE da 1,35 a 2,3 (LTE-Advanced), NR da 3 a 5.",
		"Ogni apparato parte con una portante; aggiungendone altre (fino allo spettro posseduto) aumenti la capacità. La sectorizzazione a 6 settori dà circa +85% senza nuovi siti.",
		"Il backhaul limita tutto il sito: un ponte radio porta 400 Mbps, la fibra 10 Gbps.",
	]],
	["Pianificazione automatica", [
		"Nella scheda Rete trovi i pianificatori: il piano di capacità aggiunge TRX e portanti fino al limite dello spettro e collega in fibra i siti con il ponte radio saturo; il piano di copertura costruisce tralicci nelle città e nelle zone popolate ancora scoperte; la sectorizzazione porta i siti saturi a 6 settori; la densificazione costruisce nuovi siti a 1–2 km da quelli saturi che non hanno più margini.",
		"Il traffico dati cresce del 40–60% l'anno: senza investimenti continui la qualità scende, i clienti se ne vanno e il CdA perde fiducia.",
	]],
	["Operatori virtuali (MVNO)", [
		"Con buona copertura e qualità ricevi proposte da operatori virtuali (supermercati, banche, marchi digitali). Pagano un canone mensile per cliente ospitato, ma i loro clienti usano la tua rete. Se la qualità scende sotto il 50% possono rescindere; alla scadenza propongono il rinnovo a un canone più basso.",
	]],
	["Mercato e clienti", [
		"Tre segmenti (giovani, famiglie, business) scelgono con un modello logit: prezzo, minuti, SMS, dati, copertura, qualità della rete e notorietà del marchio. Puoi conquistare solo chi vive nelle zone coperte.",
		"La penetrazione delle SIM segue una curva logistica reale: nel 1995 pochi hanno un cellulare, nel 2010 più di uno a testa. Il traffico dati esplode con 3G e 4G.",
	]],
	["Conti economici", [
		"Ricavi: canoni dei clienti e terminazione delle chiamate in arrivo. Costi: affitto e energia dei siti, backhaul, apparati, canoni di spettro, interconnessione, assistenza clienti, acquisizione clienti (CAC), rete vendita, personale, IT, marketing.",
		"La linea di credito dipende da EBITDA e attivi. Ammortamenti e interessi riducono l'utile; le tasse si pagano solo sugli utili.",
	]],
	["Scorciatoie", [
		"Spazio: pausa / riprendi · 1, 2, 3: velocità · F5: salvataggio rapido (slot 1) · F1: questa guida · Rotella: zoom mappa · Tasto destro o centrale: trascina la mappa.",
	]],
]


func _ready() -> void:
	_v = UI.page(self)


func refresh() -> void:
	if _v.get_child_count() > 0:
		return
	UI.header(_v, "Guida", "Concetti tecnici ed economici della simulazione")
	var r := UI.hbox(8)
	r.add_child(UI.button("Riavvia il tutorial", func():
		screen.show_tab("map")
		screen.start_tutorial()))
	_v.add_child(r)
	for sec in SECTIONS:
		var p := UI.panel(UI.PANEL2, 16)
		_v.add_child(p)
		var v := UI.vbox(8)
		p.add_child(v)
		v.add_child(UI.label(sec[0], 17, UI.ACCENT, UI.font_semibold))
		for para in sec[1]:
			var l := UI.label(para, 14, UI.TEXT)
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			v.add_child(l)
