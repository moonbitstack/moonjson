///|
test "moonjson formal laws" {
  assert_eq(@laws.clamp_nest_depth(-3), 0)
  assert_eq(@laws.clamp_nest_depth(2048), 1024)
  assert_eq(@laws.clamp_nest_depth(128), 128)
  assert_eq(@laws.remaining_input_bytes(20, 100), 80)
  assert_true(@laws.valid_array_index(3, 8))
  assert_eq(@laws.pointer_escape_len_mono(10, 3), 13)
  assert_true(@laws.jcs_order_antisym(0x0041, 0xD83D))
  assert_eq(@laws.repair_close_bounded(4, 16), 4)
}
