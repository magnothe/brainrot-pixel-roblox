--!strict
-- Passes e skins dados de graça a uma conta, para testar sem comprar. Valem em qualquer progresso dela
-- (o de verdade e o de server/Gravacao) e voltam sozinhos se ela apagar o progresso.
-- É o número da conta (UserId), e não o nome. Fica só no servidor. Para tirar, apague a linha e publique de novo
-- (o que já foi dado fica no progresso).
export type Brinde = { passes: { string }, skins: boolean? }

local Brindes: { [number]: Brinde } = {
	[2433677116] = { passes = { "vip", "speed5" }, skins = true }, -- Fidoleeboy: Passe Brainrot, velocidade 5× e todas as skins
	[9262995887] = { passes = { "vip", "speed5" } }, -- lucaso00905: Passe Brainrot e velocidade 5×
}

return Brindes
