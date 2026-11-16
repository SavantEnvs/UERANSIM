#!/usr/bin/env bash
#
# mayhem/build.sh — builds UERANSIM's libraries with ASan+UBSan and links one libFuzzer binary plus one
# standalone reproducer per harness in mayhem/harnesses/ into /mayhem; then builds the upstream doctest
# suite (nr-tests) with normal flags in cmake-build-tests for mayhem/test.sh to run. Offline, re-runnable.
set -euo pipefail

# clang rejects SOURCE_DATE_EPOCH='' (empty) — it must be unset or a valid integer.
[ -n "${SOURCE_DATE_EPOCH:-}" ] || unset SOURCE_DATE_EPOCH

# Build knobs come from the ENVIRONMENT (overridable), with sane defaults — no if-statements,
# just parameter-expansion fallbacks. Default sanitizers are the base's ASan+UBSan (halting); override
# per build via the Dockerfile's `--build-arg SANITIZER_FLAGS="..."`.
# NB: SANITIZER_FLAGS uses `=` (no colon) on purpose — `=` only fills when the var is UNSET, so an
# explicit EMPTY value (`--build-arg SANITIZER_FLAGS=`) is honored and builds with NO sanitizers
# (useful when you want the program's natural crash / full backtrace, not an ASan report). The other
# knobs use `:=` (default on empty too). MAYHEM_JOBS sets build parallelism (falls back to nproc).
: "${SANITIZER_FLAGS=-fsanitize=address,undefined -fno-sanitize-recover=all -fno-omit-frame-pointer}"
# DEBUG_FLAGS carries DWARF debug info INDEPENDENTLY of the sanitizer off-switch (so an empty
# SANITIZER_FLAGS still yields DWARF symbols). DWARF MUST be < 4 (Mayhem triage can't read >=4); clang-19's
# plain `-g` emits DWARF-5, so `-gdwarf-3` is explicit. Apply $DEBUG_FLAGS to the fuzz/harness/standalone
# builds (NOT the test/oracle build). Rust/Go carry the same intent via their language flags below.
: "${DEBUG_FLAGS:=-g -gdwarf-3}"
: "${RUST_DEBUG_FLAGS:=-C debuginfo=2 -C force-frame-pointers=yes -C llvm-args=-gdwarf-3}"
: "${GO_DEBUG_FLAGS:=-gcflags=all=-N -l}"
: "${CC:=clang}" ; : "${CXX:=clang++}" ; : "${LIB_FUZZING_ENGINE:=-fsanitize=fuzzer}"
: "${MAYHEM_JOBS:=$(nproc)}"
# COVERAGE_FLAGS: empty by default → no effect on the normal oracle build. Set it via the Dockerfile's
# `--build-arg COVERAGE_FLAGS="-fprofile-instr-generate -fcoverage-mapping"` to instrument the TEST
# build for source-coverage measurement (how much of the project the test suite actually exercises —
# a quality signal for the oracle; complements the anti-reward-hack sabotage check). APPEND it to the
# test build's compile+link flags in step 3 (NOT the fuzz build); after `test.sh` runs, merge with
# `llvm-profdata` and report with `llvm-cov`. Empty value is honored (`=`, not `:=`).
: "${COVERAGE_FLAGS=}"
export SANITIZER_FLAGS DEBUG_FLAGS RUST_DEBUG_FLAGS GO_DEBUG_FLAGS CC CXX LIB_FUZZING_ENGINE MAYHEM_JOBS COVERAGE_FLAGS

cd "$SRC"

# asn1c's ASN__STACK_OVERFLOW_CHECK compares the addresses of two stack locals; with ASan's fake stack (the
# default use-after-return mode) those live on the heap, every decode "overflows" the stack and fails. So the
# C sources (only asn1c's) are built without use-after-return detection. The same sources add 0 to a NULL buffer
# pointer when an open type is empty (per_opentype.c:101), so UBSan's pointer-overflow check is off for them too.
# INTEGER.c:881 assembles an 8-byte constrained INTEGER with `((long)byte) << 56`, which trips shift-base on
# any value with the top bit set (a benign idiom that floods the NGAP harness), so that check is off as well.
# Every other ASan/UBSan check stays on, and on the C++ code all of them.
ASN1C_C_FLAGS="-fsanitize-address-use-after-return=never -fno-sanitize=pointer-overflow,shift-base"
FUZZ_FLAGS="$SANITIZER_FLAGS -fsanitize=fuzzer-no-link $DEBUG_FLAGS -O1 -D_GLIBCXX_ASSERTIONS"
FUZZ_BUILD="$SRC/cmake-build-fuzz"
TEST_BUILD="$SRC/cmake-build-tests"

# CMake takes the compilers from $CC/$CXX (no -DCMAKE_<LANG>_COMPILER): a -D compiler spelled differently from the
# one a first run stored makes a re-run delete its cache and drop the other -D flags.
# 1) The libraries, instrumented. Only the libraries are built here (no nr-tests, no executables).
cmake -S "$SRC" -B "$FUZZ_BUILD" -G Ninja \
    -DCMAKE_C_FLAGS="$FUZZ_FLAGS $ASN1C_C_FLAGS" -DCMAKE_CXX_FLAGS="$FUZZ_FLAGS" \
    -DBUILD_TESTS=OFF
cmake --build "$FUZZ_BUILD" -j"$MAYHEM_JOBS" --target utils common-lib gnb asn-rrc asn-ngap asn-asn1c ext

# 2) One fuzzer and one standalone reproducer per harness.
mapfile -t LIBS < <(find "$FUZZ_BUILD" -name '*.a' | sort)
INCLUDES=(-DASN_DISABLE_OER_SUPPORT -I"$SRC/src" -I"$SRC/src/lib" -I"$SRC/src/asn/asn1c" -I"$SRC/src/ext")

$CC $SANITIZER_FLAGS $DEBUG_FLAGS -c "$STANDALONE_FUZZ_MAIN" -o /tmp/standalone_main.o
$CXX $SANITIZER_FLAGS $DEBUG_FLAGS -c "$SRC/mayhem/lsan_off.cc" -o /tmp/lsan_off.o

for src in "$SRC"/mayhem/harnesses/fuzz_*.cc; do
    name="$(basename "$src" .cc)"
    $CXX -std=c++17 $FUZZ_FLAGS "${INCLUDES[@]}" -c "$src" -o "/tmp/$name.o"
    $CXX $SANITIZER_FLAGS $DEBUG_FLAGS $LIB_FUZZING_ENGINE "/tmp/$name.o" /tmp/lsan_off.o \
        -Wl,--start-group "${LIBS[@]}" -Wl,--end-group -lsctp -lpthread -o "/mayhem/$name"
    $CXX $SANITIZER_FLAGS $DEBUG_FLAGS "/tmp/$name.o" /tmp/standalone_main.o /tmp/lsan_off.o \
        -Wl,--start-group "${LIBS[@]}" -Wl,--end-group -lsctp -lpthread -o "/mayhem/$name-standalone"
done

# 3) The upstream doctest suite with the project's normal flags, for mayhem/test.sh to run.
cmake -S "$SRC" -B "$TEST_BUILD" -G Ninja \
    -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_C_FLAGS="$COVERAGE_FLAGS" -DCMAKE_CXX_FLAGS="$COVERAGE_FLAGS" \
    -DCMAKE_EXE_LINKER_FLAGS="$COVERAGE_FLAGS" -DBUILD_TESTS=ON
cmake --build "$TEST_BUILD" -j"$MAYHEM_JOBS" --target nr-tests
