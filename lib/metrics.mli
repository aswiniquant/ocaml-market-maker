(** Portfolio and execution metrics across simulated market-making paths. *)

type summary = {
  trials : int;
  mean_terminal_pnl : float;
  std_terminal_pnl : float;
  sharpe_ratio : float;
  mean_max_inventory : float;
  max_inventory_drawdown : int;
  avg_fills_per_path : float;
  mean_realized_spread : float;
}

val markout_cost : path:Simulator.sim_path -> horizon_steps:int -> float
val summarize : ?markout_steps:int -> Simulator.sim_path array -> summary
