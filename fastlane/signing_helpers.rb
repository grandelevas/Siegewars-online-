# frozen_string_literal: true

require "base64"
require "fileutils"
require "open3"
require "openssl"
require "tmpdir"

# Fastlane evaluates the lane inside fastlane/, then runs each action from the
# repo root. These constants are absolute so both sides agree.
module SiegeWarsSigning
  REPO_ROOT = File.expand_path("..", __dir__)
  SIGNING_OUT = File.expand_path("../signing-out", __dir__)
  XCODEPROJ = File.expand_path("../SiegeWarsOnline.xcodeproj", __dir__)
  BUILD_DIR = File.expand_path("../build", __dir__)

  module_function

  def absolute_repo_path(path)
    path = path.to_s
    return path if path.start_with?("/")

    File.expand_path(path, REPO_ROOT)
  end

  def decode_p12_base64(encoded)
    cleaned = encoded.to_s.gsub(/[[:space:]]/, "")
    raise "DISTRIBUTION_CERTIFICATE_P12_BASE64 is empty." if cleaned.empty?

    begin
      der = Base64.strict_decode64(cleaned)
    rescue ArgumentError
      raise "DISTRIBUTION_CERTIFICATE_P12_BASE64 is not valid base64 after removing whitespace and newlines."
    end
    raise "DISTRIBUTION_CERTIFICATE_P12_BASE64 decoded to empty data." if der.empty?

    der
  end

  def read_pkcs12(der, password)
    OpenSSL::PKCS12.new(der, password)
  rescue OpenSSL::PKCS12::PKCS12Error => error
    detail = error.message.to_s
    if detail.match?(/mac verify|invalid password|password/i)
      raise "The p12 decoded, but its MAC check failed. DISTRIBUTION_CERTIFICATE_PASSWORD does not match this file."
    end
    raise "The decoded bytes are not a readable PKCS#12 file (#{detail})."
  end

  # macOS `security import` rejects OpenSSL 3's default AES-256/PBKDF2/SHA-256
  # PKCS#12 with "MAC verification failed". PBE-SHA1-3DES and a SHA-1 MAC are
  # the algorithms the Security framework still accepts.
  def write_legacy_p12(key:, certificate:, password:, destination:)
    raise "DISTRIBUTION_CERTIFICATE_PASSWORD is empty" if password.to_s.empty?

    Dir.mktmpdir("siegewars-legacy-p12") do |dir|
      key_path = File.join(dir, "key.pem")
      cert_path = File.join(dir, "cert.pem")
      pass_path = File.join(dir, "pass")
      File.write(key_path, key.to_pem)
      File.write(cert_path, certificate.to_pem)
      File.write(pass_path, password)
      File.chmod(0o600, key_path, pass_path)

      attempts = [
        ["-keypbe", "PBE-SHA1-3DES", "-certpbe", "PBE-SHA1-3DES", "-macalg", "SHA1"],
        ["-legacy"],
        ["-descert", "-macalg", "SHA1"]
      ]
      errors = []
      attempts.each do |extra|
        FileUtils.rm_f(destination)
        _stdout, stderr, status = Open3.capture3(
          "openssl", "pkcs12", "-export",
          "-inkey", key_path,
          "-in", cert_path,
          "-out", destination,
          "-name", "SiegeWars Distribution",
          *extra,
          "-passout", "file:#{pass_path}"
        )
        next unless status.success? && File.file?(destination) && !File.empty?(destination)

        parsed = begin
          OpenSSL::PKCS12.new(File.binread(destination), password)
        rescue OpenSSL::PKCS12::PKCS12Error
          nil
        end
        return destination if parsed&.certificate&.to_der == certificate.to_der

        errors << scrub(stderr, password)
      end
      raise "Could not write a macOS-compatible PKCS#12 file. #{errors.compact.reject(&:empty?).join(' | ')}"
    end
  end

  def normalize_p12_file(source_path:, password:, destination:)
    der = File.binread(source_path)
    pkcs12 = read_pkcs12_with_legacy_fallback(der, password, source_path)
    write_legacy_p12(
      key: pkcs12.key,
      certificate: pkcs12.certificate,
      password: password,
      destination: destination
    )
    destination
  end

  def read_pkcs12_with_legacy_fallback(der, password, source_path)
    read_pkcs12(der, password)
  rescue StandardError
    Dir.mktmpdir("siegewars-legacy-read") do |dir|
      pem_path = File.join(dir, "identity.pem")
      pass_path = File.join(dir, "pass")
      File.write(pass_path, password)
      File.chmod(0o600, pass_path)
      _stdout, stderr, status = Open3.capture3(
        "openssl", "pkcs12", "-legacy",
        "-in", source_path,
        "-nodes",
        "-passin", "file:#{pass_path}",
        "-out", pem_path
      )
      unless status.success? && File.file?(pem_path)
        raise "Could not read the PKCS#12 file, including the OpenSSL 3 -legacy fallback. #{scrub(stderr, password)}"
      end

      pem = File.read(pem_path)
      key = OpenSSL::PKey.read(pem)
      certificate = OpenSSL::X509::Certificate.new(pem)
      Struct.new(:key, :certificate).new(key, certificate)
    end
  end

  # cert stores a DER .cer and a PEM private key whose name ends in .p12.
  def export_distribution_p12(output_dir:, certificate_path:, key_path:, password:)
    raise "DISTRIBUTION_CERTIFICATE_PASSWORD is empty" if password.to_s.empty?
    raise "cert did not leave #{certificate_path}" unless File.file?(certificate_path)
    raise "cert did not leave #{key_path}" unless File.file?(key_path)

    key = OpenSSL::PKey.read(File.binread(key_path))
    certificate = OpenSSL::X509::Certificate.new(File.binread(certificate_path))
    destination = File.join(output_dir, "distribution.p12")
    write_legacy_p12(key: key, certificate: certificate, password: password, destination: destination)
    File.chmod(0o600, destination)
    File.delete(key_path) unless File.expand_path(key_path) == File.expand_path(destination)

    encoded = Base64.strict_encode64(File.binread(destination))
    raise "Base64 export unexpectedly contained a newline" if encoded.include?("\n")

    File.write(File.join(output_dir, "distribution.p12.base64.txt"), encoded)
    File.write(
      File.join(output_dir, "README.txt"),
      "Copy distribution.p12.base64.txt into GitHub secret DISTRIBUTION_CERTIFICATE_P12_BASE64. " \
      "Use the DISTRIBUTION_CERTIFICATE_PASSWORD already stored in GitHub. Do not paste the file into chat.\n"
    )
    destination
  end

  def verify_p12_with_openssl(path, password)
    raise "Missing #{path}" unless File.file?(path)

    Dir.mktmpdir("siegewars-verify-p12") do |dir|
      pass_path = File.join(dir, "pass")
      File.write(pass_path, password)
      File.chmod(0o600, pass_path)

      attempts = [
        ["openssl", "pkcs12", "-in", path, "-nokeys", "-passin", "file:#{pass_path}"],
        ["openssl", "pkcs12", "-legacy", "-in", path, "-nokeys", "-passin", "file:#{pass_path}"]
      ]
      errors = []
      attempts.each do |command|
        stdout, stderr, status = Open3.capture3(*command)
        return true if status.success? && stdout.include?("BEGIN CERTIFICATE")

        errors << scrub(stderr, password)
      end
      raise "openssl pkcs12 could not open #{path} with DISTRIBUTION_CERTIFICATE_PASSWORD. #{errors.compact.reject(&:empty?).join(' | ')}"
    end
  end

  def scrub(text, password)
    cleaned = text.to_s
    cleaned = cleaned.gsub(password, "[redacted]") unless password.to_s.empty?
    cleaned.strip
  end
end
