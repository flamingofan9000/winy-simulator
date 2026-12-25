class_name EncounterSolver
extends RefCounted
## The rules in the Verification Manual, as code. Reads only what the player can see.

const REAL_SEAL_POINTS: int = 6


## Returns {"verdict", "reasons"}. Verdict "unknown" means evidence is insufficient.
static func solve(visitor: Encounter, database: Dictionary) -> Dictionary:
	if bool(visitor.look.get("hollow", false)):
		return {"verdict": "shoot", "reasons": PackedStringArray(["That was not Winy. No stamp stops it: shoot it."])}
	if not visitor.hold.is_empty():
		if str(visitor.answers.get("phrase", "")).contains(str(visitor.hold["phrase"])):
			return {"verdict": "winy", "reasons": PackedStringArray(["Said the pass-phrase on file: %s." % visitor.hold["phrase"]])}
		return {"verdict": "riny", "reasons": PackedStringArray(["Wrong pass-phrase. The one on file was %s." % visitor.hold["phrase"]])}
	var forged: PackedStringArray = forgeries(visitor, database)
	if not forged.is_empty():
		return {"verdict": "riny", "reasons": forged}
	var record: Dictionary = database.get(visitor.claim_id, {})
	if record.is_empty():
		return {"verdict": "reject", "reasons": PackedStringArray(["No employee record matches."])}
	var biometric: bool = false
	var reasons: PackedStringArray = []
	if visitor.thumb["available"]:
		if str(visitor.thumb["pattern"]) != str(record["thumb"]):
			return {"verdict": "reject", "reasons": PackedStringArray(["Thumbprint does not match the record."])}
		biometric = true
		reasons.append("Thumbprint matches: %s." % record["thumb"])
	if visitor.signature["available"]:
		if str(visitor.signature["style"]) != str(record["signature"]):
			return {"verdict": "reject", "reasons": PackedStringArray(["Signature does not match the record."])}
		biometric = true
		reasons.append("Signature matches the record.")
	if not biometric:
		if visitor.card.is_empty() or bool(visitor.card.get("screenshot", false)):
			return {"verdict": "unknown", "reasons": PackedStringArray(["Nothing proves who this is."])}
		if str(visitor.card.get("number", "")) != str(record["employee_no"]):
			return {"verdict": "reject", "reasons": PackedStringArray(["Card number is not on file."])}
		reasons.append("Genuine card matches the record.")
	var missing: String = missing_requirement(visitor, record)
	if not missing.is_empty():
		return {"verdict": "reject", "reasons": PackedStringArray([missing])}
	return {"verdict": "winy" if visitor.claim_id == "winy" else "staff", "reasons": reasons}


## Signs that only Riny leaves behind.
static func forgeries(visitor: Encounter, database: Dictionary) -> PackedStringArray:
	var found: PackedStringArray = []
	var riny: Dictionary = database.get("riny", {})
	if visitor.thumb["available"]:
		if bool(visitor.thumb["residue"]):
			found.append("Latex residue: the thumbprint is fake.")
		elif str(visitor.thumb["pattern"]) == str(riny.get("thumb", "")):
			found.append("The thumbprint is Riny's.")
		elif str(visitor.thumb["pattern"]) == "SMOOTH":
			found.append("The thumb has no ridges at all.")
	if visitor.signature["available"]:
		if bool(visitor.signature["traced"]):
			found.append("The signature was traced.")
		elif str(visitor.signature["style"]) == str(riny.get("signature", "")):
			found.append("The signature ends in Riny's hook.")
	if bool(visitor.look.get("smudged", false)):
		found.append("The mole is smudged ink.")
	if not visitor.card.is_empty() and not bool(visitor.card.get("screenshot", false)):
		if int(visitor.card.get("seal_points", REAL_SEAL_POINTS)) != REAL_SEAL_POINTS:
			found.append("The card seal has the wrong number of points.")
		if str(visitor.card.get("name", "")) == "Riny" or str(visitor.card.get("number", "")) == str(riny.get("employee_no", "")):
			found.append("The card belongs to Riny.")
	if bool(visitor.look.get("hollow", false)):
		found.append("No shine in the eyes, and too many teeth.")
	if bool(visitor.trick.get("lie", false)):
		found.append("Agreed with an event that never happened (trick question).")
	return found


static func missing_requirement(visitor: Encounter, record: Dictionary) -> String:
	match str(record.get("requirement", "")):
		"binary":
			if str(visitor.card.get("binary", "")) != str(record.get("binary", "-")):
				return "The binary badge does not equal the employee number."
		"license":
			if str(visitor.card.get("license", "")) != str(record.get("license", "-")):
				return "The license key does not match."
		"cert":
			for item: Dictionary in visitor.belongings:
				if item.get("proof", "") == "cert" and item.get("serial", "") == record.get("cert", "-"):
					return ""
			return "No refurbishment certificate with the right serial."
		"sticker":
			if not _has_proof(visitor, "sticker"):
				return "No Extended Support sticker."
		"tpm":
			if not _has_proof(visitor, "tpm"):
				return "No TPM 2.0 chip."
		"permit":
			if not _has_proof(visitor, "permit"):
				return "No IT Install Permit."
	return ""


static func _has_proof(visitor: Encounter, proof: String) -> bool:
	for item: Dictionary in visitor.belongings:
		if item.get("proof", "") == proof:
			return true
	return false


## How many independent pieces of evidence each settle the case on their own.
static func decisive_count(visitor: Encounter, database: Dictionary) -> int:
	# On a security hold the pass-phrase is the one thing that settles it.
	if not visitor.hold.is_empty():
		return 1
	if visitor.truth == "riny" or visitor.truth == "shoot":
		return forgeries(visitor, database).size()
	var count: int = 0
	if visitor.thumb["available"]:
		count += 1
	if visitor.signature["available"]:
		count += 1
	if count == 0 and not visitor.card.is_empty() and not bool(visitor.card.get("screenshot", false)):
		count = 1
	return count


static func is_solvable(visitor: Encounter, database: Dictionary) -> bool:
	return str(solve(visitor, database)["verdict"]) == visitor.truth
