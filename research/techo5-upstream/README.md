# The clock's TECHO5 patch, on current TECHO5 main

`echod-sparrow.patch` is [research/v26/echod-sparrow.patch](../v26/echod-sparrow.patch) (five commits on
TECHO5 `d54c80b`) rebased onto TECHO5 `868595e` (2026-12-12). It applied without conflicts; the build-constraint lines the first commit edits were then run through `gofmt`.

```
git clone https://github.com/HuskerMinion/techo5 && cd techo5
git checkout -b sparrow 868595e
git am /path/to/this-repo/research/techo5-upstream/echod-sparrow.patch
```

Checked on that base: the Show build cross-compiles for the clock
(`GOOS=linux GOARCH=arm GOARM=7 CGO_ENABLED=0 go build ./cmd/echod`), and TECHO5's tests for every build
tag in its CONTRIBUTING.md (run as a non-root user) fail only the same four tests on every tag, all sandbox-related (no IPv6, no eMMC, one date-dependent forecast test) and in packages the patch does not touch; `go vet` is clean. Not yet flashed: the
clock still runs the v26 build on `d54c80b`.

For upstreaming, the first commit (the older Dot-build variant, `-tags dot,donut,sparrow`) can be dropped:
the clock runs the Show build with `sparrow` detected at runtime (commits 3 to 5), like the ThinkSmart View.
