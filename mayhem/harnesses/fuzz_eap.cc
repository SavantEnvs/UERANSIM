// Fuzzes the EAP PDU decoder (EAP-AKA' / EAP-AKA attribute parsing).
#include <cstddef>
#include <cstdint>
#include <stdexcept>

#include <lib/nas/eap.hpp>
#include <utils/octet_view.hpp>

extern "C" int LLVMFuzzerTestOneInput(const uint8_t *data, size_t size)
{
    try
    {
        auto eap = eap::DecodeEapPdu(OctetView{data, size});
        return eap ? 0 : -1;
    }
    catch (const std::out_of_range &)
    {
        // OctetView's signal for a read past the end. The caller of DecodeEapPdu (the IE decoder in
        // lib/nas/ie6.cpp) catches it the same way and treats the EAP message as absent.
        return -1;
    }
}
