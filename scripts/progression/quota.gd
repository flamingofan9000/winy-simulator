class_name Quota
## The daily quota: a number of correct verdicts the department owes, together.
## Each one short is fined from the shared money, which can go into debt. Debt
## charges interest overnight and, past the limit, closes the company. All of it
## lives in the campaign, so the host's copy is what every player sees. In
## Compatibility Mode with someone too old to see it, the quota is not enforced.

## Share of the day's visitors that must be judged correctly, by difficulty.
const SHARE: Array = [0.6, 0.7, 0.8]
## Dollars per verdict short.
const FINE: Array = [25, 40, 55]
const DEBT_LIMIT: int = -200
const INTEREST: float = 0.1
const REPUTATION_COST: int = 3


static func state() -> Dictionary:
	return GameManager.campaign.get("quota", {}) if Compat.has("quotas") else {}


static func need() -> int:
	return int(state().get("need", 0))


static func got() -> int:
	return int(state().get("got", 0))


## Sets today's figure. A shift resumed halfway keeps the one it started with.
static func open(day: int, visitors: int) -> void:
	# Opened even while paused, so it is current if the older player leaves.
	if int((GameManager.campaign.get("quota", {}) as Dictionary).get("day", 0)) == day:
		return
	# The last day ends in something worse than a fine.
	var owed: int = 0 if day >= GameManager.LAST_DAY else maxi(1, floori(visitors * float(SHARE[GameManager.difficulty()])))
	GameManager.campaign["quota"] = {"day": day, "need": owed, "got": 0, "settled": false, "fine": 0}


static func count(correct: int) -> void:
	if not state().is_empty() and not bool(state().get("settled", false)):
		GameManager.campaign["quota"]["got"] = correct


## Charges for whatever is missing. Safe to call again: it only charges once.
static func settle(correct: int) -> Dictionary:
	if state().is_empty():
		return {}
	count(correct)
	var today: Dictionary = GameManager.campaign["quota"]
	if not bool(today["settled"]):
		today["settled"] = true
		var short: int = maxi(0, int(today["need"]) - int(today["got"]))
		# The first day is for learning where the stamps are.
		if short > 0 and int(today["day"]) > 1:
			today["fine"] = short * int(FINE[GameManager.difficulty()])
			GameManager.add_money(-int(today["fine"]))
			GameManager.add_reputation(-REPUTATION_COST)
	return today.duplicate()


## Overnight, on the way to the next day.
static func charge_interest() -> void:
	var amount: int = ceili(-GameManager.money() * INTEREST) if GameManager.money() < 0 and Compat.has("quotas") else 0
	GameManager.campaign["interest"] = amount
	if amount > 0:
		GameManager.add_money(-amount)


static func bankrupt() -> bool:
	return GameManager.money() < DEBT_LIMIT


static func cash(amount: int) -> String:
	return "-$%d" % -amount if amount < 0 else "$%d" % amount


## For the morning memo.
static func memo() -> String:
	if need() <= 0:
		return ""
	var text: String = "TODAY'S QUOTA: %d correct verdicts, as a department." % need()
	if int(state().get("day", 0)) <= 1:
		text += " Practice day: missing it costs nothing."
	else:
		text += " Each one short costs %s." % cash(int(FINE[GameManager.difficulty()]))
	if GameManager.money() < 0:
		var interest: int = int(GameManager.campaign.get("interest", 0))
		text += "\nTHE COMPANY IS IN DEBT: %s%s. Below %s it closes." % [cash(GameManager.money()),
			"" if interest == 0 else " (%s interest overnight)" % cash(interest), cash(DEBT_LIMIT)]
	return text


## For the end-of-day report.
static func verdict(result: Dictionary) -> String:
	if int(result.get("need", 0)) <= 0:
		return ""
	var text: String = "Quota %d/%d: " % [int(result["got"]), int(result["need"])]
	if int(result["got"]) >= int(result["need"]):
		text += "met."
	elif int(result["fine"]) > 0:
		text += "MISSED. Fined %s." % cash(int(result["fine"]))
	else:
		text += "missed. No fine on a practice day."
	if GameManager.money() < 0:
		text += "  In debt: 10% interest overnight."
	return text
