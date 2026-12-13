using System.Security.Cryptography;
using System.Text;

namespace HairSalonApi.Services;

/// <summary>
/// Pre-hashes Unicode NFC passwords with SHA-256 (64 ASCII hex chars) before BCrypt(11)
/// so UTF-8 passwords over 72 bytes are never truncated.
/// </summary>
public interface IPasswordHasher
{
    string HashPassword(string rawPassword);
    bool VerifyPassword(string rawPassword, string storedHash);
    void RunDummyVerify(string rawPassword);
}

public sealed class Sha256BcryptPasswordHasher : IPasswordHasher
{
    private const int WorkFactor = 11;
    // Constant dummy hash with WorkFactor=11 used solely for anti-enumeration timing equalization
    private const string DummyHash = "$2a$11$jOZ.fsR4lsiGV7XZOepSduvFLfHWl06fSvboS/rv68k51RH5bN1ZC";

    public string HashPassword(string rawPassword)
    {
        var shaHex = ComputeNfcSha256Hex(rawPassword);
        return BCrypt.Net.BCrypt.HashPassword(shaHex, WorkFactor);
    }

    public bool VerifyPassword(string rawPassword, string storedHash)
    {
        if (string.IsNullOrWhiteSpace(storedHash))
        {
            return false;
        }

        var shaHex = ComputeNfcSha256Hex(rawPassword);
        return BCrypt.Net.BCrypt.Verify(shaHex, storedHash);
    }

    public void RunDummyVerify(string rawPassword)
    {
        var shaHex = ComputeNfcSha256Hex(rawPassword);
        _ = BCrypt.Net.BCrypt.Verify(shaHex, DummyHash);
    }

    public static string ComputeNfcSha256Hex(string rawPassword)
    {
        var normalized = rawPassword.Normalize(NormalizationForm.FormC);
        var bytes = Encoding.UTF8.GetBytes(normalized);
        var digest = SHA256.HashData(bytes);
        return Convert.ToHexStringLower(digest);
    }
}
