# `GtpTask::handleUdpReceive` crashes on a malformed GTP-U datagram

`src/gnb/gtp/task.cpp` (`GtpTask::handleUdpReceive`) calls `gtp::DecodeGtpMessage` on every datagram
received on UDP/2152 and then reads `gtp->msgType` without a null check and without a `try`/`catch`.
The decoder has two documented ways to reject a datagram, and the task handles neither:

| input | what the decoder does | what the gNB does |
| --- | --- | --- |
| `version0.bin` (1 byte, `0x00`) | GTP version is not 1, returns `nullptr` | null-pointer dereference (SIGSEGV) |
| `empty.bin` (0 bytes) | `OctetView::read()` throws `std::out_of_range` | uncaught exception, `std::terminate` |

Anyone who can send a UDP packet to the gNB's N3 address can stop the gNB with one datagram.

Fix, in `handleUdpReceive`: `try { ... } catch (const std::out_of_range &) { return; }` around the decode and
`if (!gtp) return;` before the `switch`.

Mayhem does not report this bug. `mayhem/harnesses/fuzz_gtp.cc` fuzzes the decoder under its own contract
(a `nullptr` result and `std::out_of_range` are rejections), so `defects: 0` on the `fuzz-gtp` target does not
clear `handleUdpReceive`. `empty.bin` and `version0.bin` are bare datagrams, as the gNB receives them on
UDP/2152; they are not in `testsuite/`. To confirm the fix, send each to a running gNB's N3 address
(e.g. `nc -u -w1 <gnb-n3-ip> 2152 < version0.bin`) and check that the gNB keeps running.
