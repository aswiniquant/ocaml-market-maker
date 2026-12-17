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

let default_params =
  {
    s0 = 100.0;
    q0 = 0;
    max_inventory = 10;
    horizon = 1.0;
    sigma = 0.2;
    gamma = 0.1;
    kappa = 1.5;
    arrival_a = 140.0;
    terminal_penalty = 0.0;
  }

let is_pos_finite x = Float.is_finite x && x > 0.0
let is_nonneg_finite x = Float.is_finite x && x >= 0.0

let validate_params (p : params) : (params, string) result =
  if not (Float.is_finite p.s0 && p.s0 > 0.0) then
    Error "s0 must be finite and > 0"
  else if p.max_inventory <= 0 then
    Error "max_inventory must be > 0"
  else if abs p.q0 > p.max_inventory then
    Error "abs q0 must be <= max_inventory"
  else if not (is_nonneg_finite p.horizon) then
    Error "horizon must be finite and >= 0"
  else if not (is_pos_finite p.sigma) then
    Error "sigma must be finite and > 0"
  else if not (is_pos_finite p.gamma) then
    Error "gamma must be finite and > 0"
  else if not (is_pos_finite p.kappa) then
    Error "kappa must be finite and > 0"
  else if not (is_pos_finite p.arrival_a) then
    Error "arrival_a must be finite and > 0"
  else if not (is_nonneg_finite p.terminal_penalty) then
    Error "terminal_penalty must be finite and >= 0"
  else
    Ok p

let validate_params_exn (p : params) : params =
  match validate_params p with
  | Ok p -> p
  | Error msg -> invalid_arg ("Types.validate_params_exn: " ^ msg)

let string_of_side = function
  | Buy -> "Buy"
  | Sell -> "Sell"
