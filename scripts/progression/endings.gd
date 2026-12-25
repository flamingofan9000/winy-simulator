class_name Endings
extends RefCounted
## Every ending, its gallery hint, and how a final victory is judged.

const ORDER: Array[String] = ["employee_month", "riny_takeover", "bankruptcy", "identity_crisis", "real_winy", "winy_enterprise", "never_registered", "restored"]

const DATA: Dictionary = {
	"employee_month": {
		"title": "Employee of the Month",
		"hint": "See the story through with an exceptional accuracy rating.",
		"text": "Your photograph goes up in the lobby. It is a photograph of Winy. It has always been a photograph of Winy. You get a voucher for one (1) sandwich, and the plaque spells your name correctly, which is a company first.",
	},
	"riny_takeover": {
		"title": "Riny Takeover",
		"hint": "Let the wrong man through the door far too often.",
		"text": "Riny moves into the corner office, then the other corner offices. Company policy is now pickle smoothies. Your badge reprints itself as RINY (ASSISTANT). He is, annoyingly, quite a good manager.",
	},
	"bankruptcy": {
		"title": "Corporate Bankruptcy",
		"hint": "Mistakes are expensive. Make a great many of them.",
		"text": "The company cannot afford to verify anyone. The doors are left open. Gary now runs the building. Gary is doing fine. (A kindly bailout lets you try that day again.)",
	},
	"identity_crisis": {
		"title": "Identity Crisis",
		"hint": "Reach the very end after a career of getting people wrong.",
		"text": "Riny is gone, but you have misidentified so many people that nobody is sure who they are. The department is renamed 'Guessing'. You are promoted to Head of Guessing.",
	},
	"real_winy": {
		"title": "The Real Winy",
		"hint": "See it through to the end. Not everything gets fixed.",
		"text": "You reclaim your desk. Some terminals still flicker and the third floor has not come back. But at 9:00 sharp the badge reader says WINY, and means it.",
	},
	"winy_enterprise": {
		"title": "Winy Enterprise",
		"hint": "Finish rich, licensed and thoroughly upgraded.",
		"text": "With premium everything, you license yourself. By spring there are five hundred of you, billed annually. The quarterly report just says 'synergy' and a drawing of your face.",
	},
	"never_registered": {
		"title": "Never Registered",
		"hint": "Find every piece of hidden evidence, then check what you were told not to.",
		"text": "You search the original registry for WINY. 0 results. There was a RINY, employee number one, and a chair. You have been verifying people at a company that never hired you, and doing a lovely job. The computer asks: CREATE ACCOUNT?",
	},
	"restored": {
		"title": "Headquarters Restored",
		"hint": "At the very end, leave nothing in the building broken.",
		"text": "Six terminals glow blue. Lights return floor by floor. Mrs. Penn walks in holding a mug and asks what she missed. Everyone's record says exactly who they are. It is the most beautiful spreadsheet you have ever seen.",
	},
}


static func evaluate_victory(campaign: Dictionary, terminals_restored: int, checked_own_record: bool) -> String:
	var total: int = int(campaign.get("correct", 0)) + int(campaign.get("wrong", 0))
	var accuracy: float = 100.0 if total == 0 else 100.0 * float(campaign.get("correct", 0)) / total
	var discoveries: int = (campaign.get("discoveries", []) as Array).size()
	var upgrades: Array = campaign.get("upgrades", [])
	if checked_own_record and discoveries >= GameManager.DISCOVERIES.size():
		return "never_registered"
	if total >= 20 and accuracy < 55.0:
		return "identity_crisis"
	if total >= 20 and accuracy >= 92.0:
		return "employee_month"
	if upgrades.size() >= 8 and upgrades.has("premium_license"):
		return "winy_enterprise"
	if terminals_restored >= 6:
		return "restored"
	return "real_winy"
