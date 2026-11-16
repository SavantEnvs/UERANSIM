// Fuzzes the RRC UPER decoders the UE (DL channels) and gNB (UL channels) run on received PDUs.
// The first byte picks the logical channel, as the RRC task does by the type of the RLS PDU.
#include <cstddef>
#include <cstdint>

#include <lib/rrc/encode.hpp>

template <typename T>
static int DecodeAs(asn_TYPE_descriptor_t &desc, const uint8_t *data, size_t size)
{
    T *pdu = rrc::encode::Decode<T>(desc, data, size);
    if (pdu == nullptr)
        return -1;
    asn::Free(desc, pdu);
    return 0;
}

extern "C" int LLVMFuzzerTestOneInput(const uint8_t *data, size_t size)
{
    if (size < 1)
        return -1;
    uint8_t channel = data[0] % 8;
    data++;
    size--;

    switch (channel)
    {
    case 0:
        return DecodeAs<ASN_RRC_BCCH_BCH_Message>(asn_DEF_ASN_RRC_BCCH_BCH_Message, data, size);
    case 1:
        return DecodeAs<ASN_RRC_BCCH_DL_SCH_Message>(asn_DEF_ASN_RRC_BCCH_DL_SCH_Message, data, size);
    case 2:
        return DecodeAs<ASN_RRC_DL_CCCH_Message>(asn_DEF_ASN_RRC_DL_CCCH_Message, data, size);
    case 3:
        return DecodeAs<ASN_RRC_DL_DCCH_Message>(asn_DEF_ASN_RRC_DL_DCCH_Message, data, size);
    case 4:
        return DecodeAs<ASN_RRC_PCCH_Message>(asn_DEF_ASN_RRC_PCCH_Message, data, size);
    case 5:
        return DecodeAs<ASN_RRC_UL_CCCH_Message>(asn_DEF_ASN_RRC_UL_CCCH_Message, data, size);
    case 6:
        return DecodeAs<ASN_RRC_UL_CCCH1_Message>(asn_DEF_ASN_RRC_UL_CCCH1_Message, data, size);
    default:
        return DecodeAs<ASN_RRC_UL_DCCH_Message>(asn_DEF_ASN_RRC_UL_DCCH_Message, data, size);
    }
}
