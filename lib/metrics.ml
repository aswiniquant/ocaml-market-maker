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

let markout_cost ~(path : Simulator.sim_path) ~horizon_steps : float =
  let n_pts = Array.length path.points in
  if n_pts <= 1 || path.fills = [] then 0.0
  else
    let dt = path.points.(1).time -. path.points.(0).time in
    let h_steps = max 1 horizon_steps in
    let total_cost = ref 0.0 in
    let count = ref 0 in
    List.iter
      (fun (f : Types.fill_event) ->
        let idx =
          if dt <= 0.0 then 0
          else min (n_pts - 1) (max 0 (int_of_float (Float.round (f.time /. dt))))
        in
        let future_idx = min (n_pts - 1) (idx + h_steps) in
        let mid_future = path.points.(future_idx).mid_price in
        (* Adverse selection: loss from mid moving unfavorably after fill *)
        (* Positive = post-fill markout alpha; negative = adverse selection loss *)
        let cost =
          match f.side with
          | Buy -> mid_future -. f.price
          | Sell -> f.price -. mid_future
        in
        total_cost := !total_cost +. cost;
        incr count)
      path.fills;
    if !count = 0 then 0.0 else !total_cost /. float_of_int !count

let summarize ?(markout_steps = 5) (paths : Simulator.sim_path array) : summary =
  let n = Array.length paths in
  if n = 0 then invalid_arg "Metrics.summarize: empty paths array";
  let nf = float_of_int n in
  let pnls = Array.map (fun (p : Simulator.sim_path) -> p.terminal_pnl) paths in
  let mean_pnl = Array.fold_left ( +. ) 0.0 pnls /. nf in
  let var_pnl =
    if n <= 1 then 0.0
    else
      let sq =
        Array.fold_left
          (fun acc x ->
            let d = x -. mean_pnl in
            acc +. (d *. d))
          0.0 pnls
      in
      sq /. float_of_int (n - 1)
  in
  let std_pnl = sqrt (max 0.0 var_pnl) in
  let sharpe = if std_pnl > 1e-12 then mean_pnl /. std_pnl else 0.0 in
  let sum_max_inv =
    Array.fold_left
      (fun acc (p : Simulator.sim_path) -> acc + p.max_abs_inventory)
      0 paths
  in
  let mean_max_inv = float_of_int sum_max_inv /. nf in
  let max_dd =
    Array.fold_left
      (fun best (p : Simulator.sim_path) -> max best p.max_abs_inventory)
      0 paths
  in
  let total_fills =
    Array.fold_left
      (fun acc (p : Simulator.sim_path) -> acc + List.length p.fills)
      0 paths
  in
  let avg_fills = float_of_int total_fills /. nf in
  let total_markout =
    Array.fold_left
      (fun acc p -> acc +. markout_cost ~path:p ~horizon_steps:markout_steps)
      0.0 paths
  in
  {
    trials = n;
    mean_terminal_pnl = mean_pnl;
    std_terminal_pnl = std_pnl;
    sharpe_ratio = sharpe;
    mean_max_inventory = mean_max_inv;
    max_inventory_drawdown = max_dd;
    avg_fills_per_path = avg_fills;
    mean_realized_spread = total_markout /. nf;
  }
