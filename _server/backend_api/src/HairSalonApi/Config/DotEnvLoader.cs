using Microsoft.Extensions.Configuration;

namespace HairSalonApi.Config;

/// <summary>
/// Loads optional local .env entries and maps flat environment keys (JWT_SECRET, DEMO_MODE, DEMO_RESET_PIN)
/// into ASP.NET Core hierarchical configuration keys without overriding explicit process environment variables.
/// </summary>
public static class DotEnvLoader
{
    public static void LoadLocalConfiguration(WebApplicationBuilder builder)
    {
        var fileOverrides = LoadDotEnvFromAncestors(builder.Environment.ContentRootPath);
        if (fileOverrides.Count > 0)
        {
            builder.Configuration.AddInMemoryCollection(fileOverrides);
        }

        // Include optional git-ignored appsettings.Local.json if already present
        var localSettingsPath = Path.Combine(builder.Environment.ContentRootPath, "appsettings.Local.json");
        if (File.Exists(localSettingsPath))
        {
            builder.Configuration.AddJsonFile(localSettingsPath, optional: true, reloadOnChange: false);
        }

        // Map standard flat env vars used by .env / start-demo.bat to hierarchical config keys
        var mapped = new Dictionary<string, string?>(StringComparer.OrdinalIgnoreCase);

        MapFlatKey(builder.Configuration, mapped, "JWT_SECRET", "Jwt:Secret");
        MapFlatKey(builder.Configuration, mapped, "DEMO_MODE", "DemoMode:Enabled");
        MapFlatKey(builder.Configuration, mapped, "DEMO_RESET_PIN", "DemoMode:ResetPin");

        if (mapped.Count > 0)
        {
            builder.Configuration.AddInMemoryCollection(mapped);
        }
    }

    private static void MapFlatKey(
        IConfiguration configuration,
        Dictionary<string, string?> target,
        string flatKey,
        string hierarchicalKey)
    {
        var envValue = Environment.GetEnvironmentVariable(flatKey);
        var val = !string.IsNullOrWhiteSpace(envValue) ? envValue : configuration[flatKey];

        if (!string.IsNullOrWhiteSpace(val) && !val.StartsWith("CHANGE_ME", StringComparison.OrdinalIgnoreCase))
        {
            target[hierarchicalKey] = val.Trim();
        }
    }

    private static Dictionary<string, string?> LoadDotEnvFromAncestors(string startPath)
    {
        var result = new Dictionary<string, string?>(StringComparer.OrdinalIgnoreCase);
        var dir = new DirectoryInfo(startPath);

        for (var i = 0; i < 4 && dir is not null; i++)
        {
            var envFile = Path.Combine(dir.FullName, ".env");
            if (File.Exists(envFile))
            {
                foreach (var rawLine in File.ReadAllLines(envFile))
                {
                    var line = rawLine.Trim();
                    if (string.IsNullOrEmpty(line) || line.StartsWith('#'))
                    {
                        continue;
                    }

                    var idx = line.IndexOf('=');
                    if (idx <= 0)
                    {
                        continue;
                    }

                    var key = line[..idx].Trim();
                    var value = line[(idx + 1)..].Trim();

                    if (value.Length >= 2 &&
                        ((value.StartsWith('"') && value.EndsWith('"')) ||
                         (value.StartsWith('\'') && value.EndsWith('\''))))
                    {
                        value = value[1..^1];
                    }

                    if (!string.IsNullOrWhiteSpace(Environment.GetEnvironmentVariable(key)))
                    {
                        continue;
                    }

                    var normalizedKey = key.Replace("__", ":", StringComparison.Ordinal);
                    result[normalizedKey] = value;
                }

                break;
            }

            dir = dir.Parent;
        }

        return result;
    }
}
