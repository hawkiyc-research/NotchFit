// Signs release builds with one fixed, self-signed certificate. Used through ./sign_release.sh.
//
//   release_signer init                   create the certificate and private key (once)
//   release_signer sign <app>             sign an app with it
//   release_signer check <app>            verify that an app carries the pinned certificate
//   release_signer self-test <app> <dir>  test with throwaway certificates; leaves signed copies in <dir>
//
// Why: an ad-hoc signature identifies one exact build, so macOS and Homebrew see every update as a
// different app and ask the user to allow it again. With a fixed certificate the identity is
// "this bundle identifier, signed with this certificate", which stays the same across versions.
//
// The private key is kept in an encrypted file in the home folder and its password in the login
// keychain. The repository only holds the certificate's SHA-256 (Resources/ReleaseSigner.sha256).
import CryptoKit
import Foundation
import Security

let bundleID = "io.github.hawkiyc.NotchFit"
/// The plain program inside the app (Helper/NotchFitKeep.swift). It is signed first: the app's signature covers it.
let helperPath = "Contents/Helpers/NotchFitKeep", helperID = bundleID + ".keep"
let pinURL = URL(fileURLWithPath: "Resources/ReleaseSigner.sha256")
// One folder for the release keys of all projects, kept apart from the files an app leaves behind.
let keyFolder = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".release-signing", isDirectory: true)
let keyURL = keyFolder.appendingPathComponent("NotchFit.p12")

struct Failure: Error { let text: String }

func require(_ ok: Bool, _ text: @autoclosure () -> String) throws {
    if !ok { throw Failure(text: text()) }
}

func check(_ status: OSStatus, _ step: String) throws {
    let reason = SecCopyErrorMessageString(status, nil) as String? ?? "unknown error"
    try require(status == errSecSuccess, "\(step) failed: \(reason) (\(status))")
}

func hex(_ digest: some Sequence<UInt8>) -> String { digest.map { String(format: "%02x", $0) }.joined() }

// MARK: - Certificate and key

struct NewIdentity {
    let pin: String
    let password: String
    let payload: Data
}

func openssl(_ arguments: [String], input: Data = Data(), environment: [String: String] = [:]) throws -> Data {
    let process = Process(), stdin = Pipe(), stdout = Pipe()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/openssl")
    process.arguments = arguments
    process.environment = environment
    process.standardInput = stdin
    process.standardOutput = stdout
    process.standardError = FileHandle.nullDevice
    try process.run()
    // Inputs are a few kilobytes, below the pipe buffer, so writing first cannot block.
    try stdin.fileHandleForWriting.write(contentsOf: input)
    try stdin.fileHandleForWriting.close()
    let output = stdout.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    try require(process.terminationStatus == 0, "openssl \(arguments[0]) failed (\(process.terminationStatus))")
    return output
}

/// Creates a certificate that can only sign code. The unencrypted key stays in memory.
func makeIdentity(name: String, days: Int) throws -> NewIdentity {
    let key = try openssl(["genrsa", "3072"])
    let certificatePEM = try openssl(["req", "-x509", "-new", "-key", "/dev/stdin", "-sha256", "-days", String(days),
                                      "-subj", "/CN=\(name)",
                                      "-addext", "basicConstraints=critical,CA:FALSE",
                                      "-addext", "keyUsage=critical,digitalSignature",
                                      "-addext", "extendedKeyUsage=critical,codeSigning"], input: key)
    let certificate = try openssl(["x509", "-outform", "der"], input: certificatePEM)
    var random = [UInt8](repeating: 0, count: 32)
    try check(SecRandomCopyBytes(kSecRandomDefault, random.count, &random), "Creating a password")
    let password = hex(random)
    // Passed in the environment, not as an argument, so it never shows up in a process list.
    // Security.framework reads the 3DES variant; the password carries 256 random bits.
    let payload = try openssl(["pkcs12", "-export", "-name", name, "-passout", "env:P12_PASSWORD",
                               "-keypbe", "PBE-SHA1-3DES", "-certpbe", "PBE-SHA1-3DES", "-macalg", "sha256"],
                              input: key + certificatePEM, environment: ["P12_PASSWORD": password])
    return NewIdentity(pin: hex(SHA256.hash(data: certificate)), password: password, payload: payload)
}

/// Opens the encrypted key in memory only; nothing is added to a keychain.
func openIdentity(_ payload: Data, password: String, pin: String) throws -> SecIdentity {
    var items: CFArray?
    let options = [kSecImportExportPassphrase: password, kSecImportToMemoryOnly: true] as CFDictionary
    try check(SecPKCS12Import(payload as CFData, options, &items), "Opening the signing key")
    guard let entry = (items as? [[CFString: Any]])?.first, let value = entry[kSecImportItemIdentity] else {
        throw Failure(text: "The key file holds no signing identity")
    }
    let identity = value as! SecIdentity
    var certificate: SecCertificate?
    try check(SecIdentityCopyCertificate(identity, &certificate), "Reading the certificate")
    let actual = hex(SHA256.hash(data: SecCertificateCopyData(certificate!) as Data))
    try require(actual == pin, "The key file does not match the pinned certificate")
    return identity
}

func readPin() throws -> String {
    guard let text = try? String(contentsOf: pinURL, encoding: .utf8) else {
        throw Failure(text: "\(pinURL.relativePath) is missing. Create the signing identity first: ./sign_release.sh init")
    }
    let pin = text.trimmingCharacters(in: .whitespacesAndNewlines)
    try require(pin.count == 64 && pin.allSatisfy { "0123456789abcdef".contains($0) }, "\(pinURL.relativePath) is not a SHA-256")
    return pin
}

/// Read-only and locked (the Finder's "Locked" flag): it cannot be changed, moved or deleted by accident.
/// To replace it on purpose, unlock it first: chflags nouchg <file>
func lock(_ file: URL) throws {
    try FileManager.default.setAttributes([.posixPermissions: 0o400, .immutable: true], ofItemAtPath: file.path)
}

// MARK: - Login keychain

func passwordItem(_ pin: String) -> [CFString: Any] {
    [kSecClass: kSecClassGenericPassword, kSecAttrService: "NotchFit release signing", kSecAttrAccount: pin]
}

func storePassword(_ password: String, pin: String) throws {
    var item = passwordItem(pin)
    item[kSecValueData] = Data(password.utf8)
    item[kSecAttrLabel] = "NotchFit release signing"
    try check(SecItemAdd(item as CFDictionary, nil), "Saving the key password in the keychain")
}

func loadPassword(pin: String) throws -> String {
    var query = passwordItem(pin)
    query[kSecReturnData] = true
    var result: CFTypeRef?
    try check(SecItemCopyMatching(query as CFDictionary, &result), "Reading the key password from the keychain")
    return String(decoding: result as! Data, as: UTF8.self)
}

// MARK: - Signing

/// codesign needs the identity in a keychain. This is the Security.framework call behind it, which
/// also takes an identity held in memory. It is only used here, never in the app.
func sign(_ app: URL, with identity: SecIdentity) throws {
    try addSignature(to: app.appendingPathComponent(helperPath), identifier: helperID, with: identity)
    try addSignature(to: app, identifier: bundleID, with: identity)
}

private func addSignature(to code: URL, identifier: String, with identity: SecIdentity) throws {
    typealias Create = @convention(c) (CFDictionary, UInt32, UnsafeMutablePointer<Unmanaged<CFTypeRef>?>) -> OSStatus
    typealias AddSignature = @convention(c) (CFTypeRef, SecStaticCode, UInt32) -> OSStatus
    let library = dlopen("/System/Library/Frameworks/Security.framework/Security", RTLD_LAZY)
    func symbol(_ name: String) throws -> UnsafeMutableRawPointer {
        guard let pointer = dlsym(library, name) else { throw Failure(text: "\(name) is not available on this macOS version") }
        return pointer
    }
    func key(_ name: String) throws -> CFString { try symbol(name).load(as: CFString.self) }
    let create = unsafeBitCast(try symbol("SecCodeSignerCreate"), to: Create.self)
    let addSignature = unsafeBitCast(try symbol("SecCodeSignerAddSignature"), to: AddSignature.self)

    let options = [try key("kSecCodeSignerIdentity"): identity, try key("kSecCodeSignerIdentifier"): identifier] as CFDictionary
    var signer: Unmanaged<CFTypeRef>?
    try check(create(options, 0, &signer), "Preparing the signature")
    try check(addSignature(signer!.takeRetainedValue(), try staticCode(code), 0), "Signing \(code.lastPathComponent)")
}

func staticCode(_ app: URL) throws -> SecStaticCode {
    var code: SecStaticCode?
    try check(SecStaticCodeCreateWithPath(app as CFURL, [], &code), "Opening \(app.lastPathComponent)")
    return code!
}

func designatedRequirement(_ app: URL) throws -> SecRequirement {
    var requirement: SecRequirement?
    try check(SecCodeCopyDesignatedRequirement(try staticCode(app), [], &requirement), "Reading the signing identity")
    return requirement!
}

func satisfies(_ app: URL, _ requirement: SecRequirement) throws -> Bool {
    let flags = SecCSFlags(rawValue: kSecCSStrictValidate | kSecCSCheckAllArchitectures | kSecCSCheckNestedCode)
    return SecStaticCodeCheckValidity(try staticCode(app), flags, requirement) == errSecSuccess
}

/// The app and its helper are intact, have the expected identifiers and were signed with the pinned certificate.
func verify(_ app: URL, pin: String) throws {
    try verify(app.appendingPathComponent(helperPath), identifier: helperID, pin: pin)
    try verify(app, identifier: bundleID, pin: pin)
}

private func verify(_ app: URL, identifier: String, pin: String) throws {
    var info: CFDictionary?
    let flags = SecCSFlags(rawValue: kSecCSSigningInformation)
    try check(SecCodeCopySigningInformation(try staticCode(app), flags, &info), "Reading the signature")
    let details = info as? [CFString: Any]
    let leaf = (details?[kSecCodeInfoCertificates] as? [SecCertificate])?.first.map { hex(SHA256.hash(data: SecCertificateCopyData($0) as Data)) }
    try require(leaf == pin, "\(app.lastPathComponent) is not signed with the release certificate")
    try require(details?[kSecCodeInfoIdentifier] as? String == identifier, "\(app.lastPathComponent) has the wrong signing identifier")
    try require(try satisfies(app, try designatedRequirement(app)), "The signature of \(app.lastPathComponent) is not valid")
}

// MARK: - Commands

func initialize() throws {
    let files = FileManager.default
    // A new certificate would make every installed copy ask for permission again, so never replace one.
    try require(!files.fileExists(atPath: pinURL.path), "\(pinURL.relativePath) already exists. Not replacing the signing identity.")
    try require(!files.fileExists(atPath: keyURL.path), "\(keyURL.path) already exists. Not replacing the signing identity.")
    try files.createDirectory(at: keyFolder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])

    let new = try makeIdentity(name: "NotchFit Release Signing", days: 7300)
    _ = try openIdentity(new.payload, password: new.password, pin: new.pin)
    try storePassword(new.password, pin: new.pin)
    try new.payload.write(to: keyURL, options: .withoutOverwriting)
    try lock(keyURL)
    // Read everything back before the certificate is pinned.
    _ = try openIdentity(Data(contentsOf: keyURL), password: loadPassword(pin: new.pin), pin: new.pin)
    try Data((new.pin + "\n").utf8).write(to: pinURL, options: .withoutOverwriting)
    print("Created the signing identity.")
    print("  private key:  \(keyURL.path) (encrypted, locked)")
    print("  its password: login keychain, \"NotchFit release signing\"")
    print("  certificate:  \(pinURL.relativePath) (public, commit this file)")
}

func signRelease(_ app: URL) throws {
    let pin = try readPin()
    guard let payload = try? Data(contentsOf: keyURL) else {
        throw Failure(text: "\(keyURL.path) is missing. Restore it from a backup; a new key would count as a different app.")
    }
    try sign(app, with: openIdentity(payload, password: loadPassword(pin: pin), pin: pin))
    try verify(app, pin: pin)
    print("signed \(app.relativePath)")
}

/// Two versions signed with one certificate must count as the same app; anything else must not.
func selfTest(_ app: URL, in folder: URL) throws {
    let files = FileManager.default
    try files.createDirectory(at: folder, withIntermediateDirectories: true)
    let ours = try makeIdentity(name: "NotchFit Test A", days: 2), other = try makeIdentity(name: "NotchFit Test B", days: 2)
    func copy(_ name: String, version: String, signedBy new: NewIdentity) throws -> URL {
        let target = folder.appendingPathComponent(name, isDirectory: true).appendingPathComponent("NotchFit.app", isDirectory: true)
        try files.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: false)
        try files.copyItem(at: app, to: target)
        let plist = target.appendingPathComponent("Contents/Info.plist")
        let info = try NSMutableDictionary(contentsOf: plist, error: ())
        info["CFBundleShortVersionString"] = version
        // Written in place: an atomic write needs a temporary folder next to the bundle.
        try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0).write(to: plist, options: [])
        try sign(target, with: openIdentity(new.payload, password: new.password, pin: new.pin))
        try verify(target, pin: new.pin)
        return target
    }
    let first = try copy("first", version: "9.0.0", signedBy: ours)
    let second = try copy("second", version: "9.0.1", signedBy: ours)
    let foreign = try copy("foreign", version: "9.0.1", signedBy: other)
    let identity = try designatedRequirement(first)
    try require(try satisfies(second, identity), "An update signed with the same certificate was not recognised")
    try require(try !satisfies(foreign, identity), "An app signed with another certificate was accepted")
    try require((try? verify(foreign, pin: ours.pin)) == nil, "The pin accepted another certificate")
    try require(try !satisfies(second, try designatedRequirement(app)), "The ad-hoc build accepted an update")

    let key = folder.appendingPathComponent("Test.p12")
    try ours.payload.write(to: key, options: .withoutOverwriting)
    try lock(key)
    try require((try? files.removeItem(at: key)) == nil && files.fileExists(atPath: key.path), "A locked key could be deleted")
    try require((try? Data([0]).write(to: key)) == nil, "A locked key could be overwritten")
    _ = try openIdentity(Data(contentsOf: key), password: ours.password, pin: ours.pin)
    try files.setAttributes([.immutable: false], ofItemAtPath: key.path)
    print("self-test passed")
}

umask(0o077)
do {
    let arguments = Array(CommandLine.arguments.dropFirst())
    switch (arguments.first, arguments.count) {
    case ("init", 1): try initialize()
    case ("sign", 2): try signRelease(URL(fileURLWithPath: arguments[1]))
    case ("check", 2): try verify(URL(fileURLWithPath: arguments[1]), pin: readPin())
    case ("self-test", 3): try selfTest(URL(fileURLWithPath: arguments[1]), in: URL(fileURLWithPath: arguments[2]))
    default: throw Failure(text: "usage: release_signer init | sign <app> | check <app> | self-test <app> <empty folder>")
    }
} catch {
    let text = (error as? Failure)?.text ?? error.localizedDescription
    FileHandle.standardError.write(Data("error: \(text)\n".utf8))
    exit(1)
}
