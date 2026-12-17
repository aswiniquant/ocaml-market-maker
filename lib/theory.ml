let check_pos name x =
  if not (Float.is_finite x && x > 0.0) then
    invalid_arg (Printf.sprintf "Theory.%s must be finite and > 0" name)

let check_nonneg name x =
  if not (Float.is_finite x && x >= 0.0) then
    invalid_arg (Printf.sprintf "Theory.%s must be finite and >= 0" name)

let as_reservation_price ~mid ~inventory ~gamma ~sigma ~tau =
  if not (Float.is_finite mid) then invalid_arg "Theory.as_reservation_price: mid must be finite";
  if not (Float.is_finite inventory) then
    invalid_arg "Theory.as_reservation_price: inventory must be finite";
  check_pos "gamma" gamma;
  check_pos "sigma" sigma;
  check_nonneg "tau" tau;
  mid -. (inventory *. gamma *. (sigma ** 2.0) *. tau)

let as_optimal_spread ~gamma ~sigma ~tau ~kappa =
  check_pos "gamma" gamma;
  check_pos "sigma" sigma;
  check_nonneg "tau" tau;
  check_pos "kappa" kappa;
  let inv_risk = gamma *. (sigma ** 2.0) *. tau in
  let liquidity_term = (2.0 /. gamma) *. Float.log1p (gamma /. kappa) in
  inv_risk +. liquidity_term

let as_quotes ~mid ~inventory ~gamma ~sigma ~tau ~kappa : Types.quote =
  let res = as_reservation_price ~mid ~inventory ~gamma ~sigma ~tau in
  let spread = as_optimal_spread ~gamma ~sigma ~tau ~kappa in
  let half = 0.5 *. spread in
  let bid_price = Float.max 0.0 (res -. half) in
  let ask_price = res +. half in
  {
    bid_offset = Float.max 0.0 (mid -. bid_price);
    ask_offset = Float.max 0.0 (ask_price -. mid);
    bid_price;
    ask_price;
    reservation_price = res;
  }

let glt_coupling_constant ~arrival_a ~gamma ~kappa =
  check_pos "arrival_a" arrival_a;
  check_pos "gamma" gamma;
  check_pos "kappa" kappa;
  let ratio = gamma /. kappa in
  let alpha = kappa /. gamma in
  arrival_a *. ((1.0 +. ratio) ** (-.(1.0 +. alpha)))
