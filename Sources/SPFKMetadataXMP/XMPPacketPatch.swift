// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-metadata-xmp

import Foundation
import SPFKBase

/// Named property changes applied to a packet, producing the whole edited packet an
/// ``XMPPacketReview`` then judges.
///
/// Paths are `prefix:Name`, and `prefix:Struct/prefix:Field` in ``remove`` for one field of a
/// struct. A prefix resolves from ``namespaces``, then from the modeled namespaces, then from the
/// prefixes the packet already uses.
public struct XMPPacketPatch: Sendable {
    public enum Value: Sendable, Hashable {
        /// A simple value, written as the `x-default` entry when the property is a language
        /// alternative.
        case text(String)

        /// A whole array, keeping the form the property has; a new array is an `rdf:Bag`.
        case items([String])

        /// Fields of one struct, keyed `prefix:Field` in the struct's namespace. Fields not named
        /// are kept.
        case fields([String: String])
    }

    public struct Failure: Error, Sendable {
        public let refusals: [XMPPacketReview.Refusal]
    }

    public var set: [String: Value]
    public var remove: [String]

    /// URIs by prefix, for prefixes neither modeled nor in the packet.
    public var namespaces: [String: String]

    public init(set: [String: Value] = [:], remove: [String] = [], namespaces: [String: String] = [:]) {
        self.set = set
        self.remove = remove
        self.namespaces = namespaces
    }

    /// The patch applied to `packet` (`""` for none), sets before removals.
    ///
    /// - Returns: the edited packet, and the top-level paths ``remove`` names, spelled with the
    ///   prefix the toolkit uses, for ``XMPPacketReview``'s `allowRemoving`.
    public func applied(to packet: String, modeled: [XMPModeledNamespace]) throws(Failure) -> (packet: String, removing: Set<String>) {
        let current: String? = packet.trimmed.isEmpty ? nil : packet
        var resolver = Resolver(entry: namespaces, modeled: modeled)

        if let current {
            do {
                try resolver.addPrefixes(of: current)
            } catch {
                throw Failure(refusals: [.init(property: "packet", reason: "the packet can't be read: \(error.localizedDescription)")])
            }
        }

        var refusals: [XMPPacketReview.Refusal] = []
        var groups: [(path: String, writes: [XMPPropertyWrite])] = []
        var removing = Set<String>()

        let removedTopLevel = Set(remove.map { $0.split(separator: "/", maxSplits: 1).first.map(String.init) ?? $0 })

        for (path, value) in set.sorted(by: { $0.key < $1.key }) {
            if removedTopLevel.contains(path) || remove.contains(path) {
                refusals.append(.init(property: path, reason: "both set and removed"))
                continue
            }

            do throws(Refused) {
                groups.append((path, try writes(setting: path, to: value, resolver: &resolver)))
            } catch {
                refusals.append(.init(property: path, reason: error.reason))
            }
        }

        for path in remove where !set.keys.contains(path.split(separator: "/", maxSplits: 1).first.map(String.init) ?? path) {
            do throws(Refused) {
                let (write, topLevel) = try removal(of: path, resolver: &resolver)
                groups.append((path, [write]))
                removing.insert(topLevel)
            } catch {
                refusals.append(.init(property: path, reason: error.reason))
            }
        }

        guard refusals.isEmpty else { throw Failure(refusals: refusals) }

        // One write call per path, so a toolkit refusal is reported against the path it concerns.
        var working = current

        for (path, writes) in groups {
            do {
                working = try XMP.applying(writes, toPacket: working)
            } catch {
                refusals.append(.init(property: path, reason: "can't be written: \(error.localizedDescription)"))
            }
        }

        guard refusals.isEmpty else { throw Failure(refusals: refusals) }
        return (working ?? "", removing)
    }

    // MARK: - Writes

    private func writes(setting path: String, to value: Value, resolver: inout Resolver) throws(Refused) -> [XMPPropertyWrite] {
        guard !path.contains("/") else { throw Refused("set a struct's fields with an object of fields on the struct") }

        let name = try QualifiedName(path)
        let namespace = try resolver.resolve(name.prefix)

        switch value {
        case let .text(text):
            guard text.isNotEmpty else { throw Refused.empty }
            return [.simple(namespace: namespace.uri, name: name.local, value: text)]

        case let .items(items):
            guard items.isNotEmpty, !items.contains(where: \.isEmpty) else { throw Refused.empty }
            return [.arrayKeepingForm(namespace: namespace.uri, name: name.local, values: items)]

        case let .fields(fields):
            guard fields.isNotEmpty else { throw Refused("no fields to set; use remove to remove the struct") }

            return try fields.sorted(by: { $0.key < $1.key }).map { entry throws(Refused) in
                let (fieldPath, text) = entry
                let field = try QualifiedName(fieldPath)
                guard try resolver.resolve(field.prefix).uri == namespace.uri else {
                    throw Refused("the field \(fieldPath) is in another namespace than its struct")
                }
                guard text.isNotEmpty else { throw Refused("the field \(fieldPath) is empty; use remove to remove it") }

                return .structField(namespace: namespace.uri, structName: name.local, name: field.local, value: text)
            }
        }
    }

    /// The removal of `path`, and its top-level path with the toolkit's prefix.
    private func removal(of path: String, resolver: inout Resolver) throws(Refused) -> (XMPPropertyWrite, String) {
        let parts = path.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
        guard parts.count <= 2 else { throw Refused.badPath }

        let name = try QualifiedName(parts[0])
        let namespace = try resolver.resolve(name.prefix)
        let topLevel = "\(namespace.prefix):\(name.local)"

        guard parts.count == 2 else {
            return (.removal(namespace: namespace.uri, name: name.local), topLevel)
        }

        let field = try QualifiedName(parts[1])
        guard try resolver.resolve(field.prefix).uri == namespace.uri else {
            throw Refused("the field \(parts[1]) is in another namespace than its struct")
        }

        return (.structField(namespace: namespace.uri, structName: name.local, name: field.local, value: nil), topLevel)
    }
}

// MARK: - Resolution

extension XMPPacketPatch {
    private struct Refused: Error {
        let reason: String

        init(_ reason: String) {
            self.reason = reason
        }

        static let empty = Refused("empty; use remove to remove it")
        static let badPath = Refused("not a prefix:Name path")
    }

    private struct QualifiedName {
        let prefix: String
        let local: String

        init(_ path: String) throws(Refused) {
            let parts = path.split(separator: ":", omittingEmptySubsequences: false)
            guard parts.count == 2, parts.allSatisfy({ $0.isNotEmpty && !$0.contains("/") }) else { throw .badPath }

            prefix = String(parts[0])
            local = String(parts[1])
        }
    }

    /// A namespace's URI and the prefix the toolkit writes it with.
    private struct Namespace {
        let uri: String
        let prefix: String
    }

    private struct Resolver {
        let entry: [String: String]
        let modeled: [XMPModeledNamespace]
        var inPacket: [String: String] = [:]
        var registered: [String: Namespace] = [:]

        init(entry: [String: String], modeled: [XMPModeledNamespace]) {
            self.entry = entry
            self.modeled = modeled
        }

        mutating func addPrefixes(of packet: String) throws {
            for key in try XMP.changedProperties(from: nil, to: packet) {
                guard let prefix = key.path.split(separator: ":", maxSplits: 1).first.map(String.init) else { continue }
                inPacket[prefix] = inPacket[prefix] ?? key.namespace
            }
        }

        /// Registers the namespace, so the toolkit can write it, and returns the prefix it uses.
        mutating func resolve(_ prefix: String) throws(Refused) -> Namespace {
            if let known = registered[prefix] { return known }

            guard let uri = entry[prefix] ?? modeled.first(where: { $0.prefix == prefix })?.uri ?? inPacket[prefix] else {
                throw Refused("the prefix \(prefix) is not declared; name its URI in namespaces")
            }

            do {
                let namespace = Namespace(uri: uri, prefix: try XMP.registerNamespace(uri, suggestedPrefix: prefix))
                registered[prefix] = namespace
                return namespace
            } catch {
                throw Refused("the namespace \(uri) can't be registered: \(error.localizedDescription)")
            }
        }
    }
}
