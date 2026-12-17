open Market_maker

let test_validation_and_log1p () =
  Alcotest.(check bool) "invalid gamma raises" true
    (try
       ignore (Theory.as_optimal_spread ~gamma:0.0 ~sigma:0.2 ~tau:1.0 ~kappa:1.5);
       false
     with Invalid_argument _ -> true);
  Alcotest.(check bool) "invalid kappa raises" true
    (try
       ignore (Theory.as_optimal_spread ~gamma:0.1 ~sigma:0.2 ~tau:1.0 ~kappa:(-1.0));
       false
     with Invalid_argument _ -> true);
  let s_small = Theory.as_optimal_spread ~gamma:1e-8 ~sigma:0.2 ~tau:0.0 ~kappa:1.0 in
  let expected = 2.0 *. (Float.log1p 1e-8) /. 1e-8 in
  Alcotest.(check (float 1e-12)) "log1p small gamma accuracy" expected s_small

let test_monotonicity_gamma_sigma () =
  let s_g1 = Theory.as_optimal_spread ~gamma:0.05 ~sigma:2.0 ~tau:1.0 ~kappa:1.5 in
  let s_g2 = Theory.as_optimal_spread ~gamma:0.50 ~sigma:2.0 ~tau:1.0 ~kappa:1.5 in
  Alcotest.(check bool) "spread increases with gamma" true (s_g2 > s_g1);

  let s_v1 = Theory.as_optimal_spread ~gamma:0.1 ~sigma:0.1 ~tau:1.0 ~kappa:1.5 in
  let s_v2 = Theory.as_optimal_spread ~gamma:0.1 ~sigma:0.5 ~tau:1.0 ~kappa:1.5 in
  Alcotest.(check bool) "spread increases with sigma" true (s_v2 > s_v1)

let test_antisymmetry_and_boundary_shutoff () =
  let p = { Types.default_params with max_inventory = 4; horizon = 1.0 } in
  let sol_pade = Glt_solver.solve Pade_expm p in
  let sol_rk4 = Glt_solver.solve ~steps:4000 RK4 p in
  let q_max = p.max_inventory in
  for k = 0 to (2 * q_max) - 1 do
    let sym_idx = (2 * q_max) - k in
    Alcotest.(check (float 1e-6))
      (Printf.sprintf "h antisymmetry at idx %d" k)
      sol_pade.h.(k) sol_pade.h.(sym_idx);
    Alcotest.(check (float 1e-6))
      (Printf.sprintf "RK4 vs Pade h at idx %d" k)
      sol_pade.h.(k) sol_rk4.h.(k)
  done;
  let q_top = Glt_solver.optimal_quote ~sol:sol_pade ~params:p ~mid:100.0 ~inventory:q_max in
  let q_bot = Glt_solver.optimal_quote ~sol:sol_pade ~params:p ~mid:100.0 ~inventory:(-q_max) in
  Alcotest.(check bool) "bid shutoff at +Q" true (q_top.bid_offset >= 1e8);
  Alcotest.(check bool) "ask shutoff at -Q" true (q_bot.ask_offset >= 1e8);
  Alcotest.(check (float 1e-6)) "h even symmetry around q=0" 0.0 (sol_pade.h.(q_max - 1) -. sol_pade.h.(q_max + 1))

let test_hjb_ode_residual () =
  let p = { Types.default_params with max_inventory = 2; horizon = 1.0 } in
  let m = Glt_solver.build_matrix p in
  let tau = 0.1 in
  let dtau = 1e-3 in
  let sol_plus = Glt_solver.solve_at ~steps:400 Pade_expm p ~tau:(tau +. dtau) in
  let sol_minus = Glt_solver.solve_at ~steps:400 Pade_expm p ~tau:(tau -. dtau) in
  let sol_mid = Glt_solver.solve_at ~steps:400 Pade_expm p ~tau in
  let rhs = Glt_solver.matvec m sol_mid.v in
  let dim = Array.length sol_mid.v in
  let max_rel_err = ref 0.0 in
  for idx = 1 to dim - 2 do
    let dv_dtau = (sol_plus.v.(idx) -. sol_minus.v.(idx)) /. (2.0 *. dtau) in
    let scale = max 1.0 (abs_float (rhs.(idx))) in
    let rel_err = abs_float (dv_dtau -. rhs.(idx)) /. scale in
    if rel_err > !max_rel_err then max_rel_err := rel_err
  done;
  Alcotest.(check (float 1e-2)) "interior dv/dtau matches M*v(tau)" 0.0 !max_rel_err
let test_time_varying_tau_and_simulator () =
  let p = { Types.default_params with max_inventory = 3; horizon = 1.0 } in
  let sol_long = Glt_solver.solve_at Pade_expm p ~tau:1.0 in
  let sol_short = Glt_solver.solve_at Pade_expm p ~tau:0.05 in
  let q_long = Glt_solver.optimal_quote ~sol:sol_long ~params:p ~mid:100.0 ~inventory:2 in
  let q_short = Glt_solver.optimal_quote ~sol:sol_short ~params:p ~mid:100.0 ~inventory:2 in
  Alcotest.(check bool) "spread tightens as tau decreases toward 0" true
    ((q_short.ask_offset +. q_short.bid_offset) < (q_long.ask_offset +. q_long.bid_offset));

  let cfg : Simulator.sim_config =
    {
      params = p;
      arrival = Hawkes { excitation = 0.15; decay = 4.0 };
      cancel_latency = 0.01;
      dt = 0.002;
      seed = 123;
    }
  in
  let paths = Simulator.run_ensemble ~policy:Glt_pade ~config:cfg ~trials:25 in
  let sum = Metrics.summarize paths in
  Alcotest.(check int) "trial count" 25 sum.trials;
  Alcotest.(check bool) "max inventory within cap" true (sum.max_inventory_drawdown <= 3)

let () =
  Alcotest.run "ocaml-market-maker"
    [
      ( "theory_and_validation",
        [
          Alcotest.test_case "validation and log1p" `Quick test_validation_and_log1p;
          Alcotest.test_case "monotonicity in gamma and sigma" `Quick test_monotonicity_gamma_sigma;
        ] );
      ( "glt_solver",
        [
          Alcotest.test_case "antisymmetry, RK4 vs Pade, and boundary shutoff" `Quick
            test_antisymmetry_and_boundary_shutoff;
          Alcotest.test_case "interior HJB ODE residual (dv/dtau = M*v)" `Quick
            test_hjb_ode_residual;
        ] );
      ( "simulator_and_metrics",
        [
          Alcotest.test_case "time-varying tau, ensemble, and metrics" `Quick
            test_time_varying_tau_and_simulator;
        ] );
    ]
