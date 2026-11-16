// Fuzzes the RLS (radio link simulation) UDP datagram decoder shared by UE and gNB.
#include <cstddef>
#include <cstdint>

#include <lib/rls/rls_pdu.hpp>
#include <utils/octet_view.hpp>

extern "C" int LLVMFuzzerTestOneInput(const uint8_t *data, size_t size)
{
    auto msg = rls::DecodeRlsMessage(OctetView{data, size});
    return msg ? 0 : -1;
}
