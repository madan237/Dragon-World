--!strict
-- Optional Robux developer-product plumbing: a transparent direct treadmill
-- speed-up (one treadmill tier). Ordinary play never needs Robux, no paid
-- random items exist, and the product id is 0 (hidden) until a real product
-- is created in a published experience. The receipt path is complete and
-- idempotent so when an id is configured the grant is safe and auditable.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Upgrades = require(ReplicatedStorage.Shared.Upgrades)

local Products = {}

export type ResultStatus =
	"granted"
	| "duplicate"
	| "needs_kingdom"
	| "maxed"
	| "unconfigured"
	| "invalid_product"
	| "invalid_receipt"

export type Result = {
	status: ResultStatus,
	tier: number?,
	name: string?,
}

function Products.configuredProductId(): number
	local id = Config.ROBUX_PRODUCTS and Config.ROBUX_PRODUCTS.treadmill
	return if type(id) == "number" then id else 0
end

-- Apply a receipt to a loaded profile. Pure with respect to Roblox services:
-- the caller persists the profile and rebuilds the plot when the status is
-- "granted". Replaying the same PurchaseId never grants twice.
function Products.applyReceipt(profile: any, productId: number, purchaseId: string): Result
	local configured = Products.configuredProductId()
	if configured <= 0 then return { status = "unconfigured" } end
	if productId ~= configured then return { status = "invalid_product" } end
	if type(purchaseId) ~= "string" or #purchaseId == 0 or #purchaseId > 128 then
		return { status = "invalid_receipt" }
	end
	if type(profile.processedReceipts) ~= "table" then profile.processedReceipts = {} end
	if profile.processedReceipts[purchaseId] == true then
		local tier = profile.kingdom and profile.kingdom.treadmillTier
		return { status = "duplicate", tier = tier }
	end
	local kingdom = profile.kingdom
	if type(kingdom) ~= "table" then return { status = "needs_kingdom" } end
	local current = math.clamp(math.floor(tonumber(kingdom.treadmillTier) or 1), 1, #Upgrades.Treadmill)
	if current >= #Upgrades.Treadmill then
		return { status = "maxed", tier = current, name = Upgrades.treadmill(current).name }
	end
	local nextTier = current + 1
	kingdom.treadmillTier = nextTier
	profile.processedReceipts[purchaseId] = true
	return { status = "granted", tier = nextTier, name = Upgrades.treadmill(nextTier).name }
end

return Products
