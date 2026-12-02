class_name TrinketPool
extends RefCounted
## Where the game gets its trinkets from.
##
## The real source is the TrinketCatalog file at CATALOG_PATHS: one file holding every
## trinket, edited in the Inspector. If that file doesn't exist, the built-in
## placeholder trinkets below are used, so the game always has something to sell.
## (Trinkets you drag into the VendingMachine's or the loadout's own lists still
## take priority over this.)
##
## PLACEHOLDER numbers, not balanced: see design/balance-math.md.

## Where the catalog file lives. The first path that exists is used, so the file can sit
## in either folder.
const CATALOG_PATHS: Array[String] = [
	"res://Trinkets/trinket_catalog.tres",
	"res://Scripts/Trinkets/trinket_catalog.tres",
]

static var _catalog: TrinketCatalog
static var _catalog_checked: bool = false


## The catalog, or null if there is no catalog file.
static func catalog() -> TrinketCatalog:
	if not _catalog_checked:
		_catalog_checked = true
		for path in CATALOG_PATHS:
			if not ResourceLoader.exists(path):
				continue
			_catalog = load(path) as TrinketCatalog
			if _catalog != null:
				print("TrinketPool: using the catalog at %s (%d trinkets)." % [path, _catalog.trinkets.size()])
				break
			push_warning("TrinketPool: %s exists but isn't a TrinketCatalog." % path)
		if _catalog == null:
			print("TrinketPool: no usable catalog file, using the built-in trinkets.")
	return _catalog


## What the vending machine sells: the catalog's trinkets with a Shop Weight above 0
## (or the built-in six if there is no catalog).
static func defaults() -> Array[TrinketData]:
	var cat := catalog()
	if cat != null:
		var from_catalog := cat.shop_trinkets()
		if not from_catalog.is_empty():
			var names: PackedStringArray = []
			for trinket in from_catalog:
				names.append("%s (weight %s)" % [trinket.display_name, str(trinket.shop_weight)])
			print("TrinketPool: the shop can sell %d of the catalog's %d trinkets (Shop Weight above 0, as SAVED in the file): %s" % [
					from_catalog.size(), cat.trinkets.size(), ", ".join(names)])
			return from_catalog
	return _built_in_shop()


## The three trinkets the debug key Y cycles through first (a BonusAmmo, a BonusCoins
## and a DamageBoost): the first of each kind in the catalog, else the built-in ones.
static func test_basics() -> Array[TrinketData]:
	var built_in := _built_in_shop()
	var basics: Array[TrinketData] = []
	basics.append(_catalog_first(BonusAmmo, built_in[0]))
	basics.append(_catalog_first(BonusCoins, built_in[2]))
	basics.append(_catalog_first(DamageBoost, built_in[4]))
	return basics


## The seven rounds trinkets, in the order of the debug keys 1 to 7: the ones in the
## catalog, else new ones with the defaults of their script. They are not sold at the
## vending machine until their Shop Weight is above 0.
static func special_rounds() -> Array[RoundsTrinket]:
	var rounds: Array[RoundsTrinket] = []
	rounds.append(_round(ExplosiveRounds))
	rounds.append(_round(OilRounds))
	rounds.append(_round(TeslaRounds))
	rounds.append(_round(GlueRounds))
	rounds.append(_round(BlackHoleRounds))
	rounds.append(_round(SlayerRounds))
	rounds.append(_round(SerratedRounds))
	return rounds


# --- Built-in placeholders ---------------------------------------------------------

static func _built_in_shop() -> Array[TrinketData]:
	var pool: Array[TrinketData] = []
	pool.append(_ammo("Ammo Pouch", 6, 5, 6, 12.0))
	pool.append(_ammo("Ammo Crate", 10, 4, 9, 8.0))
	pool.append(_coins("Lucky Coin", 2, 5, 5, 12.0))
	pool.append(_coins("Gold Tooth", 4, 3, 8, 8.0))
	pool.append(_boost("Heavy Rounds", 2.0, 10, 4, 8, 10.0))
	pool.append(_boost("Overcharge", 3.0, 6, 3, 10, 6.0))
	return pool


static func _catalog_first(kind: GDScript, fallback: TrinketData) -> TrinketData:
	var cat := catalog()
	if cat != null:
		var found := cat.first_of(kind)
		if found != null:
			return found
	return fallback


static func _round(kind: GDScript) -> RoundsTrinket:
	var cat := catalog()
	if cat != null:
		var found := cat.first_of(kind) as RoundsTrinket
		if found != null:
			return found
	var made := kind.new() as RoundsTrinket
	made.use_placeholder_values()
	return made


static func _shop(data: TrinketData, trinket_name: String, charges: int, price: int, weight: float) -> void:
	data.display_name = trinket_name
	data.max_charges = charges
	data.price = price
	data.shop_weight = weight


static func _ammo(trinket_name: String, bullets: int, charges: int, price: int, weight: float) -> BonusAmmo:
	var data := BonusAmmo.new()
	data.bullets = bullets
	_shop(data, trinket_name, charges, price, weight)
	return data


static func _coins(trinket_name: String, coins: int, charges: int, price: int, weight: float) -> BonusCoins:
	var data := BonusCoins.new()
	data.coins = coins
	_shop(data, trinket_name, charges, price, weight)
	return data


static func _boost(trinket_name: String, multiplier: float, shots: int, charges: int,
		price: int, weight: float) -> DamageBoost:
	var data := DamageBoost.new()
	data.multiplier = multiplier
	data.boost_shots = shots
	_shop(data, trinket_name, charges, price, weight)
	return data
