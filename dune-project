(lang dune 3.16)
(name ocaml_market_maker)

(generate_opam_files)

(package
 (name ocaml_market_maker)
 (synopsis "Optimal market-making engine in OCaml: Avellaneda-Stoikov and Gueant-Lehalle-Tapia models")
 (depends
  (ocaml (>= 5.0))
  (dune (>= 3.11))
  (alcotest :with-test)))
