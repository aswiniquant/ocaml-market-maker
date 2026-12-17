(** Gueant-Lehalle-Tapia (2012) linearized ODE solver:
    dv/dtau = M * v(tau), where v_q(tau) = exp(kappa * h_q(tau)). *)

type method_kind = RK4 | Pade_expm

type solution = {
  max_inventory : int;
  tau : float;
  v : float array;
  h : float array;
}

val build_matrix : Types.params -> float array array
val matvec : float array array -> float array -> float array
val matmul : float array array -> float array array -> float array array
val expm_pade6 : float array array -> float array array
val solve_at : ?steps:int -> method_kind -> Types.params -> tau:float -> solution
val solve : ?steps:int -> method_kind -> Types.params -> solution
val optimal_quote :
  sol:solution -> params:Types.params -> mid:float -> inventory:int -> Types.quote
