// Carteira: quanto o jogador pode gastar e como se gasta. Puro.
// balance.infiniteWallet lista as moedas infinitas (ex.: ["gold", "gems", "brainCoins", "scrolls"]); [] volta ao normal.
// O saldo real continua guardado no save e não é gasto enquanto a moeda for infinita.

/** Também vale para 'scrolls' (pergaminhos, que ficam no inventário). */
export function isInfinite(currency, balance) {
  return (balance.infiniteWallet ?? []).includes(currency);
}

/** Saldo para gastar e mostrar (Infinity quando a moeda é infinita). */
export function funds(save, currency, balance) {
  return isInfinite(currency, balance) ? Infinity : save.wallet[currency] ?? 0;
}

/** Desconta o preço do saldo (não desconta nada se a moeda for infinita). */
export function pay(save, currency, price, balance) {
  if (!isInfinite(currency, balance)) save.wallet[currency] -= price;
}
