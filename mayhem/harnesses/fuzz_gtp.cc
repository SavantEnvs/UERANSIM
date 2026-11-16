// Fuzzes the GTP-U decoder the gNB runs on every datagram received on UDP/2152 (gtp::DecodeGtpMessage).
// Input = one datagram. The decoder's contract has two ways to reject a datagram: a short read throws
// std::out_of_range (OctetView::read) and a datagram that is not GTPv1 returns nullptr (src/gnb/gtp/proto.cpp).
// Both are rejections here (-1), so the fuzzer keeps reaching the deep decoder paths.
//
// The real caller, GtpTask::handleUdpReceive (src/gnb/gtp/task.cpp), handles neither case: that remote DoS is
// documented in mayhem/fuzz_gtp/known-findings/gtp-task-null-deref/ and is NOT reported by this target.
#include <cstddef>
#include <cstdint>
#include <stdexcept>

#include <gnb/gtp/proto.hpp>
#include <utils/octet_view.hpp>

extern "C" int LLVMFuzzerTestOneInput(const uint8_t *data, size_t size)
{
    OctetView datagram{data, size};

    try
    {
        auto msg = gtp::DecodeGtpMessage(datagram);
        return msg ? 0 : -1;
    }
    catch (const std::out_of_range &)
    {
        return -1;
    }
}
