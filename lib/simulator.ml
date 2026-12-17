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

let build_glt_grid ~policy ~(params : Types.params) ~n_steps ~actual_dt : Glt_solver.solution option array =
  match policy with
  | Glt_rk4 { steps } ->
      Array.init (n_steps + 1) (fun k ->
          let t = float_of_int k *. actual_dt in
          let tau = Float.max 0.0 (params.horizon -. t) in
          Some (Glt_solver.solve_at ~steps RK4 params ~tau))
  | Glt_pade ->
      Array.init (n_steps + 1) (fun k ->
          let t = float_of_int k *. actual_dt in
          let tau = Float.max 0.0 (params.horizon -. t) in
          Some (Glt_solver.solve_at Pade_expm params ~tau))
  | Avellaneda_stoikov | Naive_symmetric _ ->
      Array.make (n_steps + 1) None

let quote_for_step ~policy ~(params : Types.params) ~sol_grid ~step_idx ~mid ~inventory ~tau : Types.quote =
  match policy with
  | Avellaneda_stoikov ->
      Theory.as_quotes ~mid ~inventory:(float_of_int inventory)
        ~gamma:params.gamma ~sigma:params.sigma ~tau ~kappa:params.kappa
  | Glt_rk4 _ | Glt_pade ->
      let clamped_idx = min (Array.length sol_grid - 1) (max 0 step_idx) in
      (match sol_grid.(clamped_idx) with
      | Some sol -> Glt_solver.optimal_quote ~sol ~params ~mid ~inventory
      | None -> failwith "Simulator.quote_for_step: missing GLT solution in grid")
  | Naive_symmetric { half_spread } ->
      let hs = Float.max 0.0 half_spread in
      {
        bid_offset = hs;
        ask_offset = hs;
        bid_price = Float.max 0.0 (mid -. hs);
        ask_price = mid +. hs;
        reservation_price = mid;
      }

let run_path_with_grid ~(policy : policy) ~(config : sim_config)
    ~(sol_grid : Glt_solver.solution option array) : sim_path =
  let p = Types.validate_params_exn config.params in
  if not (Float.is_finite config.dt && config.dt > 0.0) then
    invalid_arg "Simulator.run_path: dt must be > 0";
  if not (Float.is_finite config.cancel_latency && config.cancel_latency >= 0.0) then
    invalid_arg "Simulator.run_path: cancel_latency must be >= 0";
  let rng = Random.State.make [| config.seed |] in
  let n_steps = max 1 (int_of_float (ceil (p.horizon /. config.dt))) in
  let actual_dt = p.horizon /. float_of_int n_steps in
  let _ = sol_grid in

  let mid = ref p.s0 in
  let inv = ref p.q0 in
  let cash = ref 0.0 in
  let hawkes_exc = ref 0.0 in
  let max_inv = ref (abs p.q0) in
  let fills = ref [] in
  let latency_steps = max 0 (int_of_float (floor (config.cancel_latency /. actual_dt))) in

  let q0 =
    quote_for_step ~policy ~params:p ~sol_grid ~step_idx:0
      ~mid:!mid ~inventory:!inv ~tau:p.horizon
  in
  let quote_history = Array.make (n_steps + 1) q0 in
  let points =
    Array.make (n_steps + 1)
      {
        Types.time = 0.0;
        mid_price = !mid;
        inventory = !inv;
        cash = !cash;
        mark_to_market = !cash +. (float_of_int !inv *. !mid);
        bid_price = q0.bid_price;
        ask_price = q0.ask_price;
      }
  in

  for step = 1 to n_steps do
    let t = float_of_int step *. actual_dt in
    let tau = Float.max 0.0 (p.horizon -. t) in
    let z1 = max 1e-12 (Random.State.float rng 1.0) in
    let u = Random.State.float rng 1.0 in
    let normal = sqrt (-2.0 *. log z1) *. cos (2.0 *. Float.pi *. u) in
    mid := Float.max 0.01 (!mid +. (p.sigma *. sqrt actual_dt *. normal));

    let active_q =
      if latency_steps = 0 || step <= latency_steps then
        quote_for_step ~policy ~params:p ~sol_grid ~step_idx:step
          ~mid:!mid ~inventory:!inv ~tau
      else
        quote_history.(step - latency_steps)
    in
    let current_q =
      quote_for_step ~policy ~params:p ~sol_grid ~step_idx:step
        ~mid:!mid ~inventory:!inv ~tau
    in
    quote_history.(step) <- current_q;

    let hawkes_mult =
      match config.arrival with
      | Poisson -> 1.0
      | Hawkes { excitation = _; decay } ->
          hawkes_exc := !hawkes_exc *. exp (-.decay *. actual_dt);
          1.0 +. !hawkes_exc
    in
    let bid_intensity =
      if !inv >= p.max_inventory then 0.0
      else p.arrival_a *. hawkes_mult *. exp (-.p.kappa *. active_q.bid_offset)
    in
    let ask_intensity =
      if !inv <= -p.max_inventory then 0.0
      else p.arrival_a *. hawkes_mult *. exp (-.p.kappa *. active_q.ask_offset)
    in

    (* Competing Poisson jump probabilities on [t - dt, t] *)
    let total_rate = bid_intensity +. ask_intensity in
    if total_rate > 0.0 then begin
      let p_any = 1.0 -. exp (-.total_rate *. actual_dt) in
      let draw_jump = Random.State.float rng 1.0 in
      if draw_jump < p_any then begin
        let side_draw = Random.State.float rng 1.0 in
        if side_draw < (bid_intensity /. total_rate) && !inv < p.max_inventory then begin
          inv := !inv + 1;
          cash := !cash -. active_q.bid_price;
          max_inv := max !max_inv (abs !inv);
          fills :=
            {
              Types.time = t;
              side = Buy;
              price = active_q.bid_price;
              qty = 1;
              inventory_after = !inv;
              cash_after = !cash;
            }
            :: !fills;
          match config.arrival with
          | Hawkes { excitation; _ } -> hawkes_exc := !hawkes_exc +. excitation
          | Poisson -> ()
        end
        else if !inv > -p.max_inventory then begin
          inv := !inv - 1;
          cash := !cash +. active_q.ask_price;
          max_inv := max !max_inv (abs !inv);
          fills :=
            {
              Types.time = t;
              side = Sell;
              price = active_q.ask_price;
              qty = 1;
              inventory_after = !inv;
              cash_after = !cash;
            }
            :: !fills;
          match config.arrival with
          | Hawkes { excitation; _ } -> hawkes_exc := !hawkes_exc +. excitation
          | Poisson -> ()
        end
      end
    end;

    let mtm = !cash +. (float_of_int !inv *. !mid) in
    points.(step) <-
      {
        Types.time = t;
        mid_price = !mid;
        inventory = !inv;
        cash = !cash;
        mark_to_market = mtm;
        bid_price = current_q.bid_price;
        ask_price = current_q.ask_price;
      }
  done;

  let q_end = float_of_int !inv in
  let terminal_pnl =
    !cash +. (q_end *. !mid) -. (p.terminal_penalty *. (q_end ** 2.0))
  in
  {
    points;
    fills = List.rev !fills;
    terminal_pnl;
    max_abs_inventory = !max_inv;
  }

let run_path ~(policy : policy) ~(config : sim_config) : sim_path =
  let p = config.params in
  let n_steps = max 1 (int_of_float (ceil (p.horizon /. config.dt))) in
  let actual_dt = p.horizon /. float_of_int n_steps in
  let sol_grid = build_glt_grid ~policy ~params:p ~n_steps ~actual_dt in
  run_path_with_grid ~policy ~config ~sol_grid

let run_ensemble ~(policy : policy) ~(config : sim_config) ~(trials : int) : sim_path array =
  if trials <= 0 then invalid_arg "Simulator.run_ensemble: trials must be > 0";
  let p = config.params in
  let n_steps = max 1 (int_of_float (ceil (p.horizon /. config.dt))) in
  let actual_dt = p.horizon /. float_of_int n_steps in
  let sol_grid = build_glt_grid ~policy ~params:p ~n_steps ~actual_dt in
  Array.init trials (fun i ->
      let cfg_i = { config with seed = config.seed + (i * 1_000_003) } in
      run_path_with_grid ~policy ~config:cfg_i ~sol_grid)
