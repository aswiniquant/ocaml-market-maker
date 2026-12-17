(** Avellaneda-Stoikov and Gueant-Lehalle-Tapia closed-form and analytical helpers. *)

val as_reservation_price :
  mid:float -> inventory:float -> gamma:float -> sigma:float -> tau:float -> float

val as_optimal_spread :
  gamma:float -> sigma:float -> tau:float -> kappa:float -> float

val as_quotes :
  mid:float ->
  inventory:float ->
  gamma:float ->
  sigma:float ->
  tau:float ->
  kappa:float ->
  Types.quote

val glt_coupling_constant : arrival_a:float -> gamma:float -> kappa:float -> float
