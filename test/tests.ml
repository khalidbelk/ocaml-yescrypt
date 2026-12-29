open OUnit2

module Y = Yescrypt

let hex_printer list = String.concat "; " (List.map (Printf.sprintf "%02x") list)
let int_list_of_bytes bytes =
  bytes
    |> Bytes.to_seq
    |> Seq.map Char.code
    |> List.of_seq

let test_yescrypt _ =
  let expected = "$y$j1.$C3qEg/$pXKYOq1TxqjvePu9vt0KaEmMxCZ2MtbZiX2V1pPsZh7" in
  let derived_key = Y.yescrypt ~passwd:"password" ~salt:"NaCl" ~n:16 ~r:1 ~p:1
  in
    assert_equal ~printer:(fun s -> Printf.sprintf "%s\n" s) expected derived_key

let test_yescrypt_2 _ =
  let expected = "$y$j4D.4$n/$2yTMuh1vMkRH9VRE9jx1RsGVJgUe3Q7/9cFXC8cXaH7" in
  let derived_key = Y.yescrypt ~passwd:"p" ~salt:"s" ~n:128 ~r:16 ~p:8
  in
    assert_equal ~printer:(fun s -> Printf.sprintf "%s\n" s) expected derived_key

(* Lengths that exactly fill malloc chunks (16 and 64 on macOS, 24 on glibc),
    where missing NUL terminator used to make C read past the password. *)
let test_yescrypt_password_lengths _ =
  List.iter (fun (len, expected) ->
    let hash _ = Y.yescrypt ~passwd:(String.make len 'a') ~salt:"NaCl" ~n:16 ~r:1 ~p:1 in
    (* repeating because the bug is random, depends on leftover memory *)
    List.init 20 hash
      |> List.iter (assert_equal ~msg:(Printf.sprintf "length %d" len) ~printer:Fun.id expected)
  ) [
    16, "$y$j1.$C3qEg/$xyc0Kx6a1YkW5ZxsXsB0bSLsMd3a3/ex1LEkOUXcC46";
    24, "$y$j1.$C3qEg/$SZI157HHZReC8NM5CWxut6OXVQLljV1F8aipGqs9aN8";
    64, "$y$j1.$C3qEg/$1DYyFrr.7LqV4hbR7yUYoZaZde/ya0yBOTUniPm50O/";
  ]

let test_yescrypt_embedded_nul _ =
  let hash passwd = Y.yescrypt ~passwd ~salt:"NaCl" ~n:16 ~r:1 ~p:1 in
  assert_bool "password must not be truncated at NUL char" (hash "ab\000cd" <> hash "ab")

(* 2 domains calculating their own hashes with different salts *)
let test_yescrypt_two_domains _ =
  let salt_1 = "salt-one" and salt_2 = "salt-two" in
  let hash salt = Y.yescrypt ~passwd:"password" ~salt ~n:16 ~r:1 ~p:1 in
  let hash_many salt = Domain.spawn (fun () -> List.init 2000 (fun _ -> hash salt)) in
  let compare_results expected domain =
     let domain_results = (Domain.join domain) in
      List.iter (assert_equal ~printer:Fun.id expected) domain_results in
  let expected_1 = hash salt_1 and expected_2 = hash salt_2 in
  let d_one = hash_many salt_1 in
  let d_two = hash_many salt_2 in
  compare_results expected_1 d_one;
  compare_results expected_2 d_two

(* All domains hashing simultaneously must get the right results *)
let test_yescrypt_many_domains _ =
  let hash len =
    let passwd = String.make len 'a' and salt = Printf.sprintf "salt-%d" len in
    Y.yescrypt ~passwd ~salt ~n:16 ~r:1 ~p:1 in
  let hash_all () = List.init 81 hash in
  let expected = hash_all () in
  let domains = List.init 4 (fun _ -> Domain.spawn hash_all) in
  let results = List.map Domain.join domains in
  List.iter (assert_equal ~printer:(String.concat "\n") expected) results

let assert_rejected ?(n = 16) ?(r = 1) ?(p = 1) () =
  assert_raises (Y.Yescrypt_error "invalid parameters") (fun () ->
    Y.yescrypt ~passwd:"p" ~salt:"s" ~n ~r ~p);
  assert_raises (Y.Crypto_scrypt_error "invalid parameters") (fun () ->
    Y.crypto_scrypt ~passwd:"p" ~salt:"s" ~n ~r ~p ~buf_len:64)

let test_invalid_n _ =
  assert_rejected ~n:(-1) ();
  assert_rejected ~n:0 ();
  assert_rejected ~n:182 ()

let test_invalid_r _ =
  assert_rejected ~r:0 ();
  assert_rejected ~r:(1 lsl 30) ()

let test_invalid_p _ =
  assert_rejected ~p:0 ();
  assert_rejected ~p:(1 lsl 30) ()

(* Each is ok alone, but r * p = 2^30 *)
let test_invalid_r_times_p _ =
  assert_rejected ~r:(1 lsl 15) ~p:(1 lsl 15) ()

let test_invalid_buf_len _ =
  let cases = [ -1; 0 ] in
  List.iter (fun c ->
      assert_raises (Y.Crypto_scrypt_error "buf_len must be at least 1") (fun () ->
        Y.crypto_scrypt ~passwd:"p" ~salt:"s" ~n:16 ~r:1 ~p:1 ~buf_len:c);
  ) cases

(* Tests from the official rfc 7914 scrypt tests vectors  *)
(* https://www.rfc-editor.org/rfc/rfc7914.html#page-13 *)
let test_scrypt_bytes _ =
  let expected = [
    0xfd; 0xba; 0xbe; 0x1c; 0x9d; 0x34; 0x72; 0x00; 0x78; 0x56; 0xe7; 0x19; 0x0d; 0x01; 0xe9; 0xfe;
    0x7c; 0x6a; 0xd7; 0xcb; 0xc8; 0x23; 0x78; 0x30; 0xe7; 0x73; 0x76; 0x63; 0x4b; 0x37; 0x31; 0x62;
    0x2e; 0xaf; 0x30; 0xd9; 0x2e; 0x22; 0xa3; 0x88; 0x6f; 0xf1; 0x09; 0x27; 0x9d; 0x98; 0x30; 0xda;
    0xc7; 0x27; 0xaf; 0xb9; 0x4a; 0x83; 0xee; 0x6d; 0x83; 0x60; 0xcb; 0xdf; 0xa2; 0xcc; 0x06; 0x40
  ] in
  let derived_key = Y.crypto_scrypt_bytes ~passwd:"password" ~salt:"NaCl" ~n:1024 ~r:8 ~p:16 ~buf_len:64 in
  let derived_key_bytes_list = int_list_of_bytes derived_key
  in
    assert_equal ~printer:hex_printer expected derived_key_bytes_list

let test_scrypt_bytes_2 _ =
  let expected = [
    0x77; 0xd6; 0x57; 0x62; 0x38; 0x65; 0x7b; 0x20; 0x3b; 0x19; 0xca; 0x42; 0xc1; 0x8a; 0x04; 0x97;
    0xf1; 0x6b; 0x48; 0x44; 0xe3; 0x07; 0x4a; 0xe8; 0xdf; 0xdf; 0xfa; 0x3f; 0xed; 0xe2; 0x14; 0x42;
    0xfc; 0xd0; 0x06; 0x9d; 0xed; 0x09; 0x48; 0xf8; 0x32; 0x6a; 0x75; 0x3a; 0x0f; 0xc8; 0x1f; 0x17;
    0xe8; 0xd3; 0xe0; 0xfb; 0x2e; 0x0d; 0x36; 0x28; 0xcf; 0x35; 0xe2; 0x0c; 0x38; 0xd1; 0x89; 0x06
  ] in
  let derived_key = Y.crypto_scrypt_bytes ~passwd:"" ~salt:"" ~n:16 ~r:1 ~p:1 ~buf_len:64 in
  let derived_key_bytes_list = int_list_of_bytes derived_key
  in
    assert_equal ~printer:hex_printer expected derived_key_bytes_list

let test_scrypt_bytes_3 _ =
  let expected = [
    0x21; 0x01; 0xcb; 0x9b; 0x6a; 0x51; 0x1a; 0xae; 0xad; 0xdb; 0xbe; 0x09; 0xcf; 0x70; 0xf8; 0x81;
    0xec; 0x56; 0x8d; 0x57; 0x4a; 0x2f; 0xfd; 0x4d; 0xab; 0xe5; 0xee; 0x98; 0x20; 0xad; 0xaa; 0x47;
    0x8e; 0x56; 0xfd; 0x8f; 0x4b; 0xa5; 0xd0; 0x9f; 0xfa; 0x1c; 0x6d; 0x92; 0x7c; 0x40; 0xf4; 0xc3;
    0x37; 0x30; 0x40; 0x49; 0xe8; 0xa9; 0x52; 0xfb; 0xcb; 0xf4; 0x5c; 0x6f; 0xa7; 0x7a; 0x41; 0xa4
  ] in
  let derived_key = Y.crypto_scrypt_bytes ~passwd:"pleaseletmein" ~salt:"SodiumChloride" ~n:1048576 ~r:8 ~p:1 ~buf_len:64 in
  let derived_key_bytes_list = int_list_of_bytes derived_key
  in
    assert_equal ~printer:hex_printer expected derived_key_bytes_list

let test_scrypt _ =
  let expected = "bb8f53927ad87674912f5851dd92e71b75c1611d15a7e1260dd4c7cec62148189df6ab204701367ff3b898fdf924f8df4d3f7088d60f96b580ec7ef1a8a6b046" in
  let derived_key = Y.crypto_scrypt ~passwd:"pacificState" ~salt:"808state" ~n:4 ~r:1 ~p:1 ~buf_len:64
  in
    assert_equal ~printer:(fun s -> Printf.sprintf "%s\n" s) expected derived_key

let test_scrypt_2 _ =
  let expected = "2cdd43bf50323ff0589d4b101643c59bd81e2f4bdab7569c1ab6bcf643a8ab6b255b24cbfdb70c068a3997cf3c952cd85b73518e5a9d2bbad920dfe10a3a1528" in
  let derived_key = Y.crypto_scrypt ~passwd:"ifYouDontStruggleYouDontImprove" ~salt:"epitech" ~n:128 ~r:4 ~p:1 ~buf_len:64
  in
    assert_equal ~printer:(fun s -> Printf.sprintf "%s\n" s) expected derived_key

let test_suite =
  "ocaml-yescrypt tests" >::: [
    "Yescrypt - Test 1" >:: test_yescrypt;
    "Yescrypt - Test 2" >:: test_yescrypt_2;
    "Yescrypt - Password lengths" >:: test_yescrypt_password_lengths;
    "Yescrypt - Embedded NUL" >:: test_yescrypt_embedded_nul;
    "Yescrypt - Two domains" >:: test_yescrypt_two_domains;
    "Yescrypt - Many domains" >:: test_yescrypt_many_domains;
    "Invalid n" >:: test_invalid_n;
    "Invalid r" >:: test_invalid_r;
    "Invalid p" >:: test_invalid_p;
    "Invalid r * p" >:: test_invalid_r_times_p;
    "Invalid buf_len" >:: test_invalid_buf_len;
    "Scrypt - Test 1" >:: test_scrypt;
    "Scrypt - Test 2" >:: test_scrypt_2;
    "Scrypt (bytes) - Test 1" >:: test_scrypt_bytes;
    "Scrypt (bytes) - Test 2" >:: test_scrypt_bytes_2;
    "Scrypt (bytes) - Test 3" >:: test_scrypt_bytes_3
  ]

let () =
  run_test_tt_main test_suite