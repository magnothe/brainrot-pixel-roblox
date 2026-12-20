--!strict
-- Os únicos dois canais entre cliente e servidor, criados pelo servidor.
--   Action (RemoteFunction): pedido do jogador, Action(nome, valor) → { ok, ... }
--   Feed (RemoteEvent): o servidor avisa, Feed(tipo, dados). Um canal só mantém a ordem das mensagens.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = {}

Net.FOLDER = "Remotes"

export type ActionName =
	"ready" | "pause" | "speed" | "auto" | "ult" | "collectIdle"
	| "summon" | "levelUp" | "assignSlot" | "clearSlot" | "useTeam" | "bestTeam" | "sellHero" | "variant" | "tutorial"
	| "spinStarter" | "finishStarter"
	| "startStage" | "leaveStory" | "dialogSeen"
	| "eat" | "buyOffer" | "claimFree" | "claimMission" | "claimAll" | "claimGift"
	| "claimCard" | "buyGems" | "buyRobux" | "visual"
	| "volume" | "reset"
	| "equipWeapon" | "sellWeapon" | "sellWeak" | "equipSkin" | "buySkin" | "joinEvent" | "leaveEvent"
	| "claimLevel" | "storyAuto" | "claimAchievement" | "stayOnline"
export type FeedName = "state" | "wave" | "waveEnd" | "command" | "clock" | "bought" | "event" | "eventEnd"

function Net.create(): (RemoteFunction, RemoteEvent)
	local folder = Instance.new("Folder")
	folder.Name = Net.FOLDER
	local action = Instance.new("RemoteFunction")
	action.Name = "Action"
	action.Parent = folder
	local feed = Instance.new("RemoteEvent")
	feed.Name = "Feed"
	feed.Parent = folder
	folder.Parent = ReplicatedStorage
	return action, feed
end

function Net.wait(): (RemoteFunction, RemoteEvent)
	local folder = ReplicatedStorage:WaitForChild(Net.FOLDER)
	return folder:WaitForChild("Action") :: RemoteFunction, folder:WaitForChild("Feed") :: RemoteEvent
end

return Net
