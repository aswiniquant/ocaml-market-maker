open Market_maker

let print_row label (s : Metrics.summary) =
  Printf.printf
    "%-22s | Mean PnL: %8.4f | Std: %8.4f | Sharpe: %6.3f | Avg Fills: %6.2f | Max|q|: %2d | Markout Alpha: %8.5f\n"
    label s.mean_terminal_pnl s.std_terminal_pnl s.sharpe_ratio
    s.avg_fills_per_path s.max_inventory_drawdown s.mean_realized_spread

let run_scenario ~title ~(cfg : Simulator.sim_config) ~trials arrival_label =
  let glt_paths = Simulator.run_ensemble ~policy:Glt_pade ~config:cfg ~trials in
  let as_paths = Simulator.run_ensemble ~policy:Avellaneda_stoikov ~config:cfg ~trials in
  let naive_paths =
    Simulator.run_ensemble
      ~policy:(Naive_symmetric { half_spread = 0.2 })
      ~config:cfg ~trials
  in
  Printf.printf
    "\n=== %s (trials=%d, dt=%.4f, latency=%.4f, sigma=%.2f, A=%.1f, Q=%d, pen=%.2f, %s) ===\n"
    title trials cfg.dt cfg.cancel_latency cfg.params.sigma cfg.params.arrival_a
    cfg.params.max_inventory cfg.params.terminal_penalty arrival_label;
  print_row "GLT (Pade expm)" (Metrics.summarize glt_paths);
  print_row "AS Approximation" (Metrics.summarize as_paths);
  print_row "Naive Symmetric (0.2)" (Metrics.summarize naive_paths)

let () =
  let trials = ref 2000 in
  let seed = ref 42 in
  let dt = ref 0.001 in
  let latency = ref 0.01 in
  let regime = ref "all" in
  let all_regimes = ref false in
  let specs =
    [
      ("--trials", Arg.Set_int trials, "Number of Monte Carlo paths (default: 2000)");
      ("--seed", Arg.Set_int seed, "Base RNG seed (default: 42)");
      ("--dt", Arg.Set_float dt, "Time step dt (default: 0.001)");
      ("--latency", Arg.Set_float latency, "Quote-cancel latency delta_tau (default: 0.01)");
      ( "--regime",
        Arg.Set_string regime,
        "Regime to run: calm | volatile | latency-sweep | all (default: all)" );
      ("--all-regimes", Arg.Set all_regimes, "Run all regimes and latency stress sweep");
    ]
  in
  Arg.parse specs (fun _ -> ())
    "ocaml-market-maker [--trials N] [--seed S] [--dt DT] [--latency L] [--regime R] [--all-regimes]";

  let mode = if !all_regimes then "all" else String.lowercase_ascii !regime in

  let run_calm () =
    let params =
      {
        Types.default_params with
        sigma = 0.2;
        arrival_a = 140.0;
        max_inventory = 5;
        horizon = 1.0;
      }
    in
    let cfg_poisson : Simulator.sim_config =
      {
        params;
        arrival = Poisson;
        cancel_latency = !latency;
        dt = !dt;
        seed = !seed;
      }
    in
    let cfg_hawkes : Simulator.sim_config =
      {
        params;
        arrival = Hawkes { excitation = 0.25; decay = 5.0 };
        cancel_latency = !latency;
        dt = !dt;
        seed = !seed + 1000;
      }
    in
    run_scenario ~title:"Regime 1A: Calm / High-Liquidity (Poisson)" ~cfg:cfg_poisson
      ~trials:!trials "Poisson";
    run_scenario ~title:"Regime 1B: Calm / High-Liquidity (Hawkes)" ~cfg:cfg_hawkes
      ~trials:!trials "Hawkes(0.25,5.0)"
  in

  let run_volatile () =
    let params =
      {
        Types.default_params with
        sigma = 3.0;
        arrival_a = 30.0;
        max_inventory = 4;
        terminal_penalty = 0.5;
        horizon = 1.0;
      }
    in
    let cfg : Simulator.sim_config =
      {
        params;
        arrival = Hawkes { excitation = 0.35; decay = 5.0 };
        cancel_latency = !latency;
        dt = !dt;
        seed = !seed + 2000;
      }
    in
    run_scenario
      ~title:"Regime 2: High-Volatility / Inventory-Constrained"
      ~cfg ~trials:!trials "Hawkes(0.35,5.0)"
  in

  let run_latency_sweep () =
    let params =
      {
        Types.default_params with
        sigma = 1.5;
        arrival_a = 60.0;
        max_inventory = 5;
        terminal_penalty = 0.25;
        horizon = 1.0;
      }
    in
    let latencies = [ 0.000; 0.005; 0.020; 0.050 ] in
    List.iteri
      (fun idx lat ->
        let cfg : Simulator.sim_config =
          {
            params;
            arrival = Hawkes { excitation = 0.35; decay = 5.0 };
            cancel_latency = lat;
            dt = !dt;
            seed = !seed + 3000 + (idx * 100);
          }
        in
        run_scenario
          ~title:(Printf.sprintf "Regime 3: Latency Stress (delta_tau=%.3f)" lat)
          ~cfg ~trials:!trials "Hawkes(0.35,5.0)")
      latencies
  in

  match mode with
  | "calm" -> run_calm ()
  | "volatile" -> run_volatile ()
  | "latency-sweep" | "latency" -> run_latency_sweep ()
  | "all" ->
      run_calm ();
      run_volatile ();
      run_latency_sweep ()
  | other ->
      Printf.eprintf "Unknown --regime '%s' (expected calm|volatile|latency-sweep|all)\n" other;
      exit 2
