import Network

/// Builds the parameter stack a ``FerryConnection`` speaks.
///
/// The length-prefix framer is always the top application protocol. `base` is everything under it.
/// Pairing passes a TLS stack with a pre-shared key (`NWParameters(tls:tcp:)` after
/// `sec_protocol_options_add_pre_shared_key`). This type does not know about passcodes or the Keychain.
public enum FerryTransport {
    /// Inserts the ferry framer above `base` and returns that same parameter object.
    ///
    /// The default base is a fresh TCP stack with no TLS. Pass a parameters object you own;
    /// this inserts the framer into it. Pairing passes `NWParameters(tls:tcp:)` after setting
    /// a pre-shared key on the TLS options.
    public static func parameters(
        base: NWParameters = NWParameters(tls: nil, tcp: NWProtocolTCP.Options())
    ) -> NWParameters {
        let framer = NWProtocolFramer.Options(definition: LengthPrefixFramer.definition)
        base.defaultProtocolStack.applicationProtocols.insert(framer, at: 0)
        return base
    }
}
