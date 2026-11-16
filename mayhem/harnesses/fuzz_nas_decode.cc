// Fuzzes the 5GS NAS message decoder (MM and SM, plain and security-protected headers).
#include <cstddef>
#include <cstdint>

#include <lib/nas/encode.hpp>
#include <utils/octet_view.hpp>

extern "C" int LLVMFuzzerTestOneInput(const uint8_t *data, size_t size)
{
    try
    {
        auto msg = nas::DecodeNasMessage(OctetView{data, size});
        (void)msg;
    }
    catch (const nas::NasDecodeError &)
    {
        // Documented failure of DecodeNasMessage() (lib/nas/encode.hpp).
        return -1;
    }
    return 0;
}
