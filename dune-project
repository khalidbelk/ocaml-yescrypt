(lang dune 3.18)
(name yescrypt)

(version 0.1.2)

(generate_opam_files true)

(source
 (github khalidbelk/ocaml-yescrypt))

(authors "Khalid B.")

(maintainers "Khalid B.")

(license "Apache-2.0")

(documentation https://khalidbelk.github.io/ocaml-yescrypt/index.html)

(package
 (maintenance_intent "(latest)")
 (conflicts (ocaml-yescrypt (<> transition))) ; renamed to 'yescrypt' !
 (name yescrypt)
 (synopsis "OCaml bindings for the Yescrypt KDF")
 (description "OCaml bindings for the Yescrypt password hashing / key derivation function.")
 (depends
  (ocaml (>= "5.0"))
  (ctypes (>= "0.20"))
  (ounit2 :with-test)
 )
 (tags
  (cryptography password-hashing kdf yescrypt scrypt ocaml bindings)))

; See the complete stanza docs at https://dune.readthedocs.io/en/stable/reference/dune-project/index.html
