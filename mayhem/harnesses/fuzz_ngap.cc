// Fuzzes the NGAP APER decoders the gNB runs on every SCTP message from the AMF (and on the
// PDU session resource setup transfer container inside it). The first byte picks the type.
#include <cstddef>
#include <cstdint>

#include <gnb/ngap/encode.hpp>

#include <asn/ngap/ASN_NGAP_NGAP-PDU.h>
#include <asn/ngap/ASN_NGAP_PDUSessionResourceSetupRequestTransfer.h>

extern "C" int LLVMFuzzerTestOneInput(const uint8_t *data, size_t size)
{
    using namespace nr::gnb;

    if (size < 1)
        return -1;
    uint8_t kind = data[0] & 1;
    data++;
    size--;

    if (kind == 0)
    {
        auto *pdu = ngap_encode::Decode<ASN_NGAP_NGAP_PDU>(asn_DEF_ASN_NGAP_NGAP_PDU, data, size);
        if (pdu == nullptr)
            return -1;
        // The receive path renders every decoded PDU as XER for the node listener.
        (void)ngap_encode::EncodeXer(asn_DEF_ASN_NGAP_NGAP_PDU, pdu);
        asn::Free(asn_DEF_ASN_NGAP_NGAP_PDU, pdu);
        return 0;
    }

    auto *transfer = ngap_encode::Decode<ASN_NGAP_PDUSessionResourceSetupRequestTransfer>(
        asn_DEF_ASN_NGAP_PDUSessionResourceSetupRequestTransfer, data, size);
    if (transfer == nullptr)
        return -1;
    asn::Free(asn_DEF_ASN_NGAP_PDUSessionResourceSetupRequestTransfer, transfer);
    return 0;
}
