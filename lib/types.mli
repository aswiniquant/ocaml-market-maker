type side = Buy | Sell

type params = {
  s0 : float;
  q0 : int;
  max_inventory : int;
  horizon : float;
  sigma : float;
  gamma : float;
  kappa : float;
  arrival_a : float;
  terminal_penalty : float;
}

type quote = {
  bid_offset : float;
  ask_offset : float;
  bid_price : float;
  ask_price : float;
  reservation_price : float;
}

type fill_event = {
  time : float;
  side : side;
  price : float;
  qty : int;
  inventory_after : int;
  cash_after : float;
}

type path_point = {
  time : float;
  mid_price : float;
  inventory : int;
  cash : float;
  mark_to_market : float;
  bid_price : float;
  ask_price : float;
}

val default_params : params
val validate_params : params -> (params, string) result
val validate_params_exn : params -> params
val string_of_side : side -> string
