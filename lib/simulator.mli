(** Event-driven Monte Carlo simulator for market-making policies. *)

type arrival_model =
  | Poisson
  | Hawkes of {
      excitation : float;
      decay : float;
    }

type policy =
  | Avellaneda_stoikov
  | Glt_rk4 of { steps : int }
  | Glt_pade
  | Naive_symmetric of { half_spread : float }

type sim_config = {
  params : Types.params;
  arrival : arrival_model;
  cancel_latency : float;
  dt : float;
  seed : int;
}

type sim_path = {
  points : Types.path_point array;
  fills : Types.fill_event list;
  terminal_pnl : float;
  max_abs_inventory : int;
}

val run_path : policy:policy -> config:sim_config -> sim_path
val run_ensemble : policy:policy -> config:sim_config -> trials:int -> sim_path array
