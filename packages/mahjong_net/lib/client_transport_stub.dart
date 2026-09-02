/// Stub implementation — selected when neither `dart:io` nor `dart:html`
/// is available (should never happen on a supported platform).
///
/// This file is imported by `client_transport.dart` via a conditional
/// import directive. It must export a `createClientTransport` function,
/// but since the return type [ClientTransport] is defined in
/// `client_transport.dart` (which imports this file), we cannot reference
/// it here without a circular dependency. Instead, we use `Never` as the
/// return type — it's a bottom type that satisfies any return.
///
/// In practice, this code path is never reached on a supported platform.
Never createClientTransport() =>
    throw UnsupportedError('ClientTransport is not supported on this platform');
