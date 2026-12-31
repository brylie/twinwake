# SPDX-License-Identifier: Apache-2.0
extends RefCounted
## Read-only conversion of formats 1–7. Old missions issued equipment and
## refunded overlapping purchases. Validate against that economy before
## converting the kit and its prerequisites to an ordinary purchase list.
const Technology := preload("res://game/model/technology.gd")
const PRICES := {
	"ibis":1,"osprey":2,"heron":3,"petrel":6,
	"decoupler":1,"pipit":1,"radial":2,"crossfeed":5,
	"stretch":1,"wide":2,"heavy_tank":3,"composite":5,
	"sensors":1,"power":1,"mapper":2,"swath":4
}
const ISSUED := {
	"hop":["shield","guidance"], "edge":["decoupler","stretch"], "arc":["heron","wide"],
	"orbit":["radial","sensors","power","mapper","bay"], "relay":["arm","port"],
	"station":["cabin"], "oru":["lander"], "land":["trail"], "platform":["heavy_tank"]
}


static func upgrade(purchases: Variant, records: Dictionary) -> Variant:
	if not purchases is Array or purchases.size()>PRICES.size(): return null
	var issued := []
	for id: String in records:
		issued.append_array(ISSUED.get(id,[]))
	var wallet := 1+2*records.size()+Technology.bonuses(records)
	var seen := []
	for id: Variant in purchases:
		if not id is String or id not in PRICES or id in seen: return null
		for need: String in Technology.NODES[id].needs:
			if need not in issued and need not in seen: return null
		if id not in issued: wallet -= PRICES[id]
		seen.append(id)
	if wallet<0: return null
	var owned := Technology.missing(issued+seen,[])
	# Preserve unspent points. This one-time adjustment never applies to
	# subsequent recoveries, even if they replace the First splash record.
	for id: String in records:
		records[id].erase("replays")
		records[id].erase("prior_rp")
	var credit := wallet-Technology.balance(records,owned)
	if credit>0 and "hop" in records: records.hop.prior_rp = float(credit) # match existing JSON record fields
	return owned
