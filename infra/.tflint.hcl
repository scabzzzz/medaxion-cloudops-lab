# Bundled "terraform" ruleset only (no external plugins to download in CI).
# "recommended" catches unused declarations, missing version constraints,
# untyped variables, deprecated syntax, etc.
plugin "terraform" {
  enabled = true
  preset  = "recommended"
}
