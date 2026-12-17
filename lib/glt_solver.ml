type method_kind = RK4 | Pade_expm

type solution = {
  max_inventory : int;
  tau : float;
  v : float array;
  h : float array;
}

let build_matrix (p : Types.params) : float array array =
  let p = Types.validate_params_exn p in
  let q_max = p.max_inventory in
  let dim = (2 * q_max) + 1 in
  let m = Array.make_matrix dim dim 0.0 in
  let c = Theory.glt_coupling_constant ~arrival_a:p.arrival_a ~gamma:p.gamma ~kappa:p.kappa in
  for i = 0 to dim - 1 do
    let q = float_of_int (i - q_max) in
    m.(i).(i) <- -0.5 *. p.kappa *. p.gamma *. (p.sigma ** 2.0) *. (q ** 2.0);
    if i > 0 then m.(i).(i - 1) <- c;
    if i + 1 < dim then m.(i).(i + 1) <- c
  done;
  m

let matvec (a : float array array) (x : float array) : float array =
  let n = Array.length x in
  let y = Array.make n 0.0 in
  for i = 0 to n - 1 do
    let sum = ref 0.0 in
    let row = a.(i) in
    for j = 0 to n - 1 do
      sum := !sum +. (row.(j) *. x.(j))
    done;
    y.(i) <- !sum
  done;
  y

let zeros n = Array.make_matrix n n 0.0

let eye n =
  let id = zeros n in
  for i = 0 to n - 1 do
    id.(i).(i) <- 1.0
  done;
  id

let mat_add alpha a beta b =
  let n = Array.length a in
  let c = zeros n in
  for i = 0 to n - 1 do
    for j = 0 to n - 1 do
      c.(i).(j) <- (alpha *. a.(i).(j)) +. (beta *. b.(i).(j))
    done
  done;
  c

let mat_scale s a =
  let n = Array.length a in
  let c = zeros n in
  for i = 0 to n - 1 do
    for j = 0 to n - 1 do
      c.(i).(j) <- s *. a.(i).(j)
    done
  done;
  c

let matmul (a : float array array) (b : float array array) : float array array =
  let n = Array.length a in
  let c = zeros n in
  for i = 0 to n - 1 do
    let row_a = a.(i) in
    let row_c = c.(i) in
    for k = 0 to n - 1 do
      let aik = row_a.(k) in
      if aik <> 0.0 then begin
        let row_b = b.(k) in
        for j = 0 to n - 1 do
          row_c.(j) <- row_c.(j) +. (aik *. row_b.(j))
        done
      end
    done
  done;
  c

(* Gaussian elimination with partial pivoting for solving A * X = B *)
let solve_linear_system (a_in : float array array) (b_in : float array array) : float array array =
  let n = Array.length a_in in
  let m = Array.length b_in.(0) in
  let a = Array.init n (fun i -> Array.copy a_in.(i)) in
  let b = Array.init n (fun i -> Array.copy b_in.(i)) in
  for col = 0 to n - 1 do
    let piv = ref col in
    let max_val = ref (abs_float a.(col).(col)) in
    for row = col + 1 to n - 1 do
      let v = abs_float a.(row).(col) in
      if v > !max_val then begin
        max_val := v;
        piv := row
      end
    done;
    if !piv <> col then begin
      let tmp_r = a.(col) in
      a.(col) <- a.(!piv);
      a.(!piv) <- tmp_r;
      let tmp_b = b.(col) in
      b.(col) <- b.(!piv);
      b.(!piv) <- tmp_b
    end;
    let diag = a.(col).(col) in
    if abs_float diag < 1e-18 then
      invalid_arg "Glt_solver.solve_linear_system: singular matrix";
    for row = col + 1 to n - 1 do
      let factor = a.(row).(col) /. diag in
      for j = col to n - 1 do
        a.(row).(j) <- a.(row).(j) -. (factor *. a.(col).(j))
      done;
      for j = 0 to m - 1 do
        b.(row).(j) <- b.(row).(j) -. (factor *. b.(col).(j))
      done
    done
  done;
  let x = zeros n in
  for col = 0 to m - 1 do
    for i = n - 1 downto 0 do
      let sum = ref b.(i).(col) in
      for j = i + 1 to n - 1 do
        sum := !sum -. (a.(i).(j) *. x.(j).(col))
      done;
      x.(i).(col) <- !sum /. a.(i).(i)
    done
  done;
  x

let norm1 a =
  let n = Array.length a in
  let best = ref 0.0 in
  for j = 0 to n - 1 do
    let col_sum = ref 0.0 in
    for i = 0 to n - 1 do
      col_sum := !col_sum +. abs_float a.(i).(j)
    done;
    if !col_sum > !best then best := !col_sum
  done;
  !best

(* True [6/6] Pade approximant with scaling and squaring:
   exp(X) = [D_6(X)]^(-1) * N_6(X), where
   even_poly(X) = 665280*I + 75600*X^2 + 840*X^4 + X^6
   odd_poly(X)  = X * (332640*I + 10080*X^2 + 42*X^4) *)
let expm_pade6 (a : float array array) : float array array =
  let n = Array.length a in
  let norm = norm1 a in
  let s =
    if norm <= 0.5 then 0
    else max 0 (int_of_float (ceil (log (norm /. 0.5) /. log 2.0)))
  in
  let scale = 1.0 /. (2.0 ** float_of_int s) in
  let x = mat_scale scale a in
  let x2 = matmul x x in
  let x4 = matmul x2 x2 in
  let x6 = matmul x2 x4 in
  let id = eye n in
  let even_part =
    mat_add 1.0 x6 1.0
      (mat_add 1.0 (mat_scale 840.0 x4) 1.0
         (mat_add 1.0 (mat_scale 75600.0 x2) 1.0 (mat_scale 665280.0 id)))
  in
  let odd_core =
    mat_add 1.0 (mat_scale 42.0 x4) 1.0
      (mat_add 1.0 (mat_scale 10080.0 x2) 1.0 (mat_scale 332640.0 id))
  in
  let odd_part = matmul x odd_core in
  let p_mat = mat_add 1.0 even_part 1.0 odd_part in
  let q_mat = mat_add 1.0 even_part (-1.0) odd_part in
  let r = ref (solve_linear_system q_mat p_mat) in
  for _ = 1 to s do
    r := matmul !r !r
  done;
  !r

let rk4_step (m : float array array) (v : float array) (dt : float) : float array =
  let n = Array.length v in
  let add_scaled base k scale =
    Array.init n (fun i -> base.(i) +. (scale *. k.(i)))
  in
  let k1 = matvec m v in
  let k2 = matvec m (add_scaled v k1 (0.5 *. dt)) in
  let k3 = matvec m (add_scaled v k2 (0.5 *. dt)) in
  let k4 = matvec m (add_scaled v k3 dt) in
  Array.init n (fun i ->
      v.(i) +. ((dt /. 6.0) *. (k1.(i) +. (2.0 *. k2.(i)) +. (2.0 *. k3.(i)) +. k4.(i))))

let solve_at ?(steps = 200) (kind : method_kind) (p : Types.params) ~(tau : float) : solution =
  let p = Types.validate_params_exn p in
  if not (Float.is_finite tau && tau >= 0.0) then
    invalid_arg "Glt_solver.solve_at: tau must be finite and >= 0";
  if steps <= 0 then invalid_arg "Glt_solver.solve_at: steps must be > 0";
  let q_max = p.max_inventory in
  let dim = (2 * q_max) + 1 in
  let m = build_matrix p in
  let v0 =
    Array.init dim (fun i ->
        let q = float_of_int (i - q_max) in
        let h_term = -.p.terminal_penalty *. (q ** 2.0) in
        exp (p.kappa *. h_term))
  in
  let v_final =
    if tau = 0.0 then v0
    else
      match kind with
      | RK4 ->
          let dt = tau /. float_of_int steps in
          let cur = ref (Array.copy v0) in
          for _ = 1 to steps do
            cur := rk4_step m !cur dt
          done;
          !cur
      | Pade_expm ->
          let scaled_m = mat_scale tau m in
          let exp_m = expm_pade6 scaled_m in
          matvec exp_m v0
  in
  let h_final =
    Array.map
      (fun vi ->
        let safe_v = max 1e-300 vi in
        log safe_v /. p.kappa)
      v_final
  in
  { max_inventory = q_max; tau; v = v_final; h = h_final }

let solve ?(steps = 200) (kind : method_kind) (p : Types.params) : solution =
  solve_at ~steps kind p ~tau:p.horizon

let optimal_quote ~(sol : solution) ~(params : Types.params) ~mid ~inventory : Types.quote =
  let p = Types.validate_params_exn params in
  let q_max = p.max_inventory in
  if abs inventory > q_max then
    invalid_arg "Glt_solver.optimal_quote: inventory out of bounds";
  let idx = inventory + q_max in
  let base_spread_term = (1.0 /. p.gamma) *. Float.log1p (p.gamma /. p.kappa) in
  let ask_shutoff = inventory <= -q_max in
  let bid_shutoff = inventory >= q_max in
  let raw_ask_off =
    if ask_shutoff then 1e9 else base_spread_term +. sol.h.(idx) -. sol.h.(idx - 1)
  in
  let raw_bid_off =
    if bid_shutoff then 1e9 else base_spread_term +. sol.h.(idx) -. sol.h.(idx + 1)
  in
  let bid_offset = Float.max 0.0 raw_bid_off in
  let ask_offset = Float.max 0.0 raw_ask_off in
  let bid_price = if bid_shutoff then 0.0 else Float.max 0.0 (mid -. bid_offset) in
  let ask_price = if ask_shutoff then infinity else mid +. ask_offset in
  (* Reservation / indifference shift anchored to mid + h_q(tau) *)
  let reservation_price = Float.max 0.0 (mid +. sol.h.(idx)) in
  {
    bid_offset;
    ask_offset;
    bid_price;
    ask_price;
    reservation_price;
  }
