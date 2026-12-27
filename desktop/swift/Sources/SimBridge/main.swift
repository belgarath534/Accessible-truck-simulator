import SimCore

// The Windows version talks to SimCore through one call: a JSON request in, a JSON reply out (Bridge.swift).

private var lastResult: [UInt8] = []

@_cdecl("bridge_alloc")
public func bridgeAlloc(_ size: Int32) -> UnsafeMutableRawPointer {
    UnsafeMutableRawPointer.allocate(byteCount: Int(max(size, 1)), alignment: 1)
}

/// Takes the request (UTF-8 JSON at ptr, len bytes; freed here) and returns a pointer to the reply.
@_cdecl("bridge_call")
public func bridgeCall(_ ptr: UnsafeMutableRawPointer, _ len: Int32) -> UnsafeRawPointer {
    let request = String(decoding: UnsafeRawBufferPointer(start: ptr, count: Int(len)), as: UTF8.self)
    ptr.deallocate()
    lastResult = Array(Bridge.shared.handle(request).utf8)
    if lastResult.isEmpty { lastResult = [0] }
    return lastResult.withUnsafeBytes { UnsafeRawPointer($0.baseAddress!) }
}

@_cdecl("bridge_result_len")
public func bridgeResultLen() -> Int32 { Int32(lastResult.count) }
