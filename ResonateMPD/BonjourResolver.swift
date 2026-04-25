/*
* The MIT License (MIT)
*
* Copyright (c) 2026 Richard Backhouse
*
* Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"),
* to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense,
* and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:
*
* The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.
*
* THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
* FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
* LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER
* DEALINGS IN THE SOFTWARE.
*/

import Foundation
import Network
import dnssd

final class BonjourResolver: NSObject, NetServiceDelegate {

    typealias CompletionHandler = (Result<(String, String, Int), Error>) -> Void

    @discardableResult
    static func resolve(endpoint: NWEndpoint, completionHandler: @escaping CompletionHandler) -> BonjourResolver {
        dispatchPrecondition(condition: .onQueue(.main))
        let resolver = BonjourResolver(endpoint: endpoint, completionHandler: completionHandler)
        resolver.start()
        return resolver
    }
    
    private init(endpoint: NWEndpoint, completionHandler: @escaping CompletionHandler) {
        self.endpoint = endpoint
        self.completionHandler = completionHandler
    }
    
    deinit {
        // If these fire the last reference to us was released while the resolve
        // was still in flight.  That should never happen because we retain
        // ourselves in `start()`.
        assert(self.refQ == nil)
        assert(self.completionHandler == nil)
    }
    
    let endpoint: NWEndpoint
    private var refQ: DNSServiceRef? = nil
    private var completionHandler: (CompletionHandler)? = nil
    
    private func start() {
        dispatchPrecondition(condition: .onQueue(.main))
        precondition(self.refQ == nil)
        precondition(self.completionHandler != nil)
        
        do {
            guard
                case .service(name: let name, type: let type, domain: let domain, interface: let interface) = self.endpoint,
                let interfaceIndex = UInt32(exactly: interface?.index ?? 0)
            else {
                throw NWError.posix(.EINVAL)
            }

            let context = Unmanaged.passUnretained(self)
            var refQLocal: DNSServiceRef? = nil
            var err = DNSServiceResolve(
                &refQLocal,
                0,
                interfaceIndex,
                name, type, domain,
                { _, _, _, err, nameQ, hostQ, port, _, _, context in
                    // We ignore the ‘more coming’ flag because we are a
                    // one-shot operation.
                    let obj = Unmanaged<BonjourResolver>.fromOpaque(context!).takeUnretainedValue()
                    obj.resolveDidComplete(err: err, nameQ: nameQ, hostQ: hostQ, port: UInt16(bigEndian: port))
                }, context.toOpaque())
            guard err == kDNSServiceErr_NoError else {
                throw NWError.dns(err)
            }
            let ref = refQLocal

            err = DNSServiceSetDispatchQueue(ref, .main)
            guard err == kDNSServiceErr_NoError else {
                DNSServiceRefDeallocate(ref)
                throw NWError.dns(err)
            }
            
            // The async operation is now started, so we retain ourselves.  This
            // is cleaned up when the operation stops in `stop(with:)`.

            self.refQ = ref
            _ = context.retain()
        } catch {
            let completionHandler = self.completionHandler
            self.completionHandler = nil
            completionHandler?(.failure(error))
        }
    }
    
    func stop() {
        self.stop(with: .failure(CocoaError(.userCancelled)))
    }
    
    private func stop(with result: Result<(String, String, Int), Error>) {
        dispatchPrecondition(condition: .onQueue(.main))

        if let ref = self.refQ {
            self.refQ = nil
            DNSServiceRefDeallocate(ref)
            
            Unmanaged.passUnretained(self).release()
        }
        
        if let completionHandler = self.completionHandler {
            self.completionHandler = nil
            completionHandler(result)
        }
    }
    
    private func resolveDidComplete(err: DNSServiceErrorType, nameQ: UnsafePointer<CChar>?, hostQ: UnsafePointer<CChar>?, port: UInt16) {
        if err == kDNSServiceErr_NoError {
            let result = (String(cString: nameQ!), String(cString: hostQ!), Int(port))
            self.stop(with: .success(result))
        } else {
            self.stop(with: .failure(NWError.dns(err)))
        }
    }
}
