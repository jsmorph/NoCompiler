# TFLM person detection (RV64): requant replaced by a faster candidate

`benchmarks/optimization/person/elf/person-orig.elf` is TensorFlow Lite Micro's person detection test, a static RV64GC
Linux `ET_EXEC` (1,000,336 bytes, sha256 `915a88eb…`). Its requantization step
`tflite::micro::MultiplyByQuantizedMultiplier` (GCC, 140 bytes at `0x8dbf4`) is replaced in the
file by a branchless 76-byte candidate (`benchmarks/optimization/person/requant/requant_fast.s`), padded with `nop`s to the
140 bytes (`benchmarks/optimization/person/requant/requant_fast_pad.s`). Every byte outside those 140 is unchanged.

## The theorem

`Person.Requant.Full.person_l4_fast_full` (axioms: see below): for coupled Linux handoffs of the
original and the patched file (same auxiliary vector and floating-point registers, system calls
answered by a fixed environment), both code images are loaded, and every run of the original from
its initial state is matched by the candidate's from its own (`Core.TotalRefine`). The results are
equal but for memory in the 140 replaced bytes and the registers a1–a7 where they are still dead.
The statement compares the original with the candidate (never with a functional specification).

It is built from:
- the region: `Person.Requant.Region.region_equiv` (module `Person.Requant.Region`), the standard pipeline (`nocompiler-rel prove
  … --kernel`, Stage2 split into `Person.Requant.{Defs,Table,Relation}`) with the 12 goals the path checker leaves
  proved by `bv_decide` (`Person.Requant.Goals`, one tactic `rq_bv` in `Person.Requant.Bv` for all twelve,
  toolkit `Person.Requant.Tokens`;
  named in `benchmarks/optimization/person/requant/requant_fast.lem`);
- the dead registers: a dead map `K` (the tool's, `nocompiler-rel prove … --dead-regs a1,…,a7`),
  with jumps `J` and call sites `C`;
- the files: `Person.Program.Original` (person-orig embedded as a tree of 8-byte leaves, read by the
  kernel only where a check needs it; its `elfL` is checked against the file's headers by
  `Person.Generated.Scan.Parsed`), `Person.Requant.Image` (the patched file, the two images equal
  outside the region, the initial states);
- `Person.Requant.InPlace` (`person_l4_fast`, every hypothesis open) and `Person.Requant.Full`
  (`person_l4_fast_full`).

The scans of the two images are hypotheses **checked by the tool** (`nocompiler-rel prove`'s Rust
precheck), the same trust as the tool that produced `K`, `J` and `C`, as H-bind in
benchmarks/optimization/unzip. They are closed Boolean checks over finite ranges:
- the CFI scan of the text: no static successor lands in requant's region;
- requant's 35 words;
- the call sites `C`;
- no `ecall` in the region;
- the region's exits and the return sites of `C` keep the observed registers;
- no pc of `K` is an `ecall`;
- `K`'s scans of the original outside the region and of the candidate's region.

The target `Person.Targets.Scans` checks them all in the kernel for person's `K` (1,025 pcs), `J`
(22) and `C` (18): `Person.Requant.FullKernel.person_l4_fast_full_kernel` is the theorem without them.
It is built from `Generated.Scan.{Cfi,Hyps,Dead,Checks}` and `Requant.FullKernel`.

| hypothesis | class |
| --- | --- |
| H-safe, H-term: the original's run has no fault and terminates | original-program obligation |
| H-dyn: dynamic jumps and `ecall`s outside requant do not land strictly inside it | original-program obligation |
| H-call, H-callsp: requant is entered dynamically only from its 18 call sites, `sp` 16-aligned there | original-program obligation |
| H-sp, H-miss-rest: the stack stays above requant's code; no other load reads it | original-program obligation |
| H-sysmiss: no system call reads requant's code | original-program obligation |
| H-deadjump: at 22 indirect jumps and returns the target keeps the registers dead | original-program obligation |
| H-pre: at every entry of requant, `x`, `m` ∈ int32, `s` ∈ [−31, 31] | input precondition |
| the image scans (9, above) | checked by the tool; by the kernel in `Person.Targets.Scans` |
| `EnvLocal E linuxFoot`: the kernel's answer depends only on the call's registers, trace and footprint | environment |

The hypotheses' exact Lean statements are audited in `statements.toml` here (below).

## Building

The `Person` library has three optional targets.  Each command runs from the repository root.

```sh
(cd lean && lake build Person.Targets.Function)
(cd lean && lake build Person.Targets.Scans)
(cd lean && lake build Person.Targets.All)
```

The whole-program conv theorems (the hot patch, the one-shot conv + requant image, the Linux
derivations) were removed. They assumed a dead stack window per pc (`DeadStackJumpHyp`), and with
the current scan data that hypothesis is false on every run that executes conv: the window is
context-insensitive, so it cannot follow conv's return into its caller. The conv results here are
function-level (`Person.Conv.Function`).

Lake builds outdated dependencies in parallel.  `LEAN_NUM_THREADS=1` selects one standard
worker per Lean process.  The convolution proofs and image scans can each take several
minutes.  `Person.Conv.FastPath.Prelude.Heads` builds separately from the three targets.

`benchmarks/optimization/person/requant/requant_fast.lean` (the hand goals for `--lemmas … --lean-check`) imports the
goal module: build it first (`lake build Person.Requant.Goals`). These goals use `bv_decide`, so
`--kernel` does not accept them.

## Axioms

The nine image scans and the ELF parsing proof use only `propext`, `Classical.choice`, and
`Quot.sound`.  The two `Person.Requant.FullKernel` theorems inherit native decisions
from the function proof.  Lean 4.36 records the additional axioms in `#print axioms`.
- `bv_decide` in the 12 requant goals (`Person.Requant.Goals.<goal>._native.bv_decide.ax_…`): the SAT
  certificates are checked by compiled code;
- `native_decide` in the region's checks (`Person.Requant.Relation.<check>._native.native_decide.ax_…`:
  the path check `rel_ok`, the table `tab_ok`, the typed checks and the certificate checks of
  `Person.Requant.Region`, under `nocompiler.native`).

`Person.NativeGuard` walks the constants the region’s theorems reach.  Outside Lean core it
rejects `extern`, `opaque`, `partial`, and `unsafe` definitions.  For `implemented_by` it uses
the library’s [constructor index check](../../../docs/trust.md#2-proof-modes).  The negative
test requires the guard to reject `refutesSMT`, which calls an SMT solver.

## Checks outside CI

Pull-request CI does not build person: it is an example, not part of the library. The by-hand
workflow `person` (`.github/workflows/person.yaml`) builds `Person.Targets.Function` and regenerates
the replay data; not the kernel scans, the program theorem or the audit. Run locally:
- `cargo run --release -p nocompiler-audit -- statements --file benchmarks/optimization/person/statements.toml`
  after `lake build Person.Targets.Function` (the audit runs Lean on the built module);
- the kernel negatives are `example`s in `Person.Program.Original` and `Person.Requant.Image` (a patch one byte off, the images'
  words swapped, a fetch inside the region), and in `Person.Generated.Scan.Hyps`
  (a call site off by one word).

## Generated files

`conv/scripts/regen-certs.sh` writes the certificates in `conv/cert/` from the checked-in inputs it
lists (`reorder-base.cert` and the `*.lines` added to it): `reorder.cert`, `reorder-img.cert` (+
labels), `reorder-block-img.cert` and `replay.cert`, the inputs of the Lean definitions `RC`, `RCI`,
`BCI` and `replayCert` (`cert convert --to lean`; `XL` is `pre-l.cert`'s). CI
(`scripts/ci/regen-check.sh`) reruns the script and compares the certificates and those definitions.
`conv/scripts/regen-typed.sh` writes `Generated/Typed/{ConvOriginal,ConvBody}` (the typed exports of
`conv/typed/`, objects linked at the addresses the proofs use); CI compares them too.
The [replay generator](conv/scripts/regen-replay.sh) runs `cert explore` on `conv/cert/replay.cert`
for the original ELF and the candidate at `0x10e000` with its trampoline.  It obtains `smtCerts`
from `cert queries --refute` and writes `Generated/Replay/{Left,Right}` with `cert pack`.
The repository records no generation command for `Generated/{Mask,Scan}/*`.

### Replay on the Lean 4.36 branch

The 12 default checks in `scripts/ci/regen-check.sh` pass.  The manual `person` workflow
adds a byte comparison of the two replay tables with `REGEN_REPLAY=1`.  That comparison
fails on this branch.  The [candidate assembly](conv/src/conv_cand.s) records the RV64
version attribute emitted by Clang 15.0.7.  Clang 18.1.3 rejects `rv64i2p0`.

With Clang 15.0.7, LLD 18.1.3, and Z3 4.8.12, two runs produced 1,125 and 1,145 left rows
and 358 right rows each.  The repository has 1,089 and 355 rows.  The three pairs have
the same 1,073 distinct left conclusions and 342 right conclusions.  The premises differ.
The [explorer](../../../crates/nocompiler-rel/src/reorder/replay.rs) gives Z3 one second
to select premises and keeps the full list when Z3 returns no core.

Both regenerated pairs passed `Person.Conv.FastPath.Left.Check` and
`Person.Conv.FastPath.Right.Check`.  Those modules use native decisions.  The aggregate
targets use the checked-in tables.

## Speed

Measured with `python3 benchmarks/optimization/person/measure.py` using `qemu-riscv64`
(`-cpu rv64,zba=true,zbb=true`, 10 untraced wall-time runs + `-d in_asm,exec,nochain` trace)
and LLVM 23.1.6 `llvm-mca` (`-iterations=100`, block-throughput model; no cache misses or branch
mispredictions). `stdout` and `stderr` are byte-identical across all three variants.

Note on `rq+conv` placement: the `ConvPerChannel` hot-patch payload (`conv_patch.s` + `conv_fast.s`
+ `nc_pair_dot.s` + 8-byte fallback trampoline from `origin/person/conv-fn`) is 1,564 bytes, while
the largest dead-function hole in `person-orig.elf` is under 264 bytes, so in-layout
`nocompiler-rel prove` cannot place it as a hot patch yet without an ELF layout change. For the
whole-program measurement below, `measure.py` places the payload in an appended `R E` `PT_LOAD`
segment at `0x110000` (replacing the unused `PT_NOTE` program header) and patches the 4-byte entry
at `0x8d3e8` (`j nc_conv_patch`); all 28 `ConvPerChannel` calls (14 layers × 2 inferences) take
`nc_conv_body` with 0 fallbacks.

### Whole program (per inference; `TestInvoke` runs 2 inferences)

| variant | 1-inf insns | vs orig | total insns (2 inf) | wall / inf (ms) |
| --- | ---: | ---: | ---: | ---: |
| `orig` (`person-orig.elf`) | 107,501,166 | 1.00× | 215,674,316 | 33.4 |
| `rq` (`requant_fast_pad.s`) | 104,998,307 | 1.02× | 210,668,605 | 31.2 |
| `rq+conv` (`rq` + `ConvPerChannel` fast path) | 57,040,499 | 1.88× | 114,753,107 | 21.1 |

### `ConvPerChannel` per layer (1st inference, inclusive of `requant`, `llvm-mca` cycles)

| op | shape (`H×W, Cin→Cout`) | orig insns | fast insns | `sifive-u74` orig | `sifive-u74` fast | speedup | `sifive-p670` orig | `sifive-p670` fast | speedup |
| ---: | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 2 | `48×48, 8→16` | 7,660,413 | 2,360,474 | 12,047,528 | 7,381,451 | 1.63× | 2,854,705 | 898,890 | 3.18× |
| 4 | `24×24, 16→32` | 5,140,779 | 1,588,538 | 7,338,438 | 4,154,457 | 1.77× | 1,770,109 | 552,304 | 3.20× |
| 6 | `24×24, 32→32` | 7,800,969 | 2,402,106 | 10,004,526 | 5,078,924 | 1.97× | 2,460,262 | 757,194 | 3.25× |
| 8 | `12×12, 32→64` | 3,897,397 | 1,209,722 | 4,999,489 | 2,547,457 | 1.96× | 1,229,595 | 380,877 | 3.23× |
| 10 | `12×12, 64→64` | 6,553,773 | 2,030,970 | 7,661,764 | 3,478,867 | 2.20× | 1,919,711 | 587,756 | 3.27× |
| 12 | `6×6, 64→128` | 3,276,073 | 1,048,058 | 3,830,173 | 1,769,099 | 2.17× | 959,747 | 302,378 | 3.17× |
| 14–22 (×5) | `6×6, 128→128` (each) | 5,931,044 | 1,900,026 | 6,491,042 | 2,728,279 | 2.38× | 1,649,848 | 517,213 | 3.19× |
| 24 | `3×3, 128→256` | 2,965,519 | 1,076,474 | 3,245,570 | 1,478,803 | 2.19× | 824,925 | 291,478 | 2.83× |
| 26 | `3×3, 256→256` | 5,620,237 | 2,051,322 | 5,906,186 | 2,549,067 | 2.32× | 1,515,024 | 538,139 | 2.82× |
| 28 | `1×1, 256→2` | 5,009 | 4,338 | 5,323 | 4,719 | 1.13× | 1,393 | 1,146 | 1.22× |
| **All 14** | **total (`rq+conv`)** | **72,575,388** | **23,272,132** | **87,494,205** | **42,084,240** | **2.08×** | **21,784,713** | **6,896,225** | **3.16×** |
| All 14 | total (`rq` only) | 72,575,388 | 71,229,940 | 87,494,205 | 86,075,351 | 1.02× | 21,784,713 | 21,113,087 | 1.03× |
