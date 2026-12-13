using System.Collections.Concurrent;
using System.Globalization;
using System.Text;
using System.Text.RegularExpressions;

namespace HairSalonApi.Services;

/// <summary>
/// Thread-safe rolling file logger writing UTC+7 logs to logs/api-.log (10 MB x max 3 files)
/// with automatic redaction of Bearer tokens and JWTs.
/// </summary>
public sealed partial class RollingFileLoggerProvider : ILoggerProvider
{
    private const long MaxFileSizeBytes = 10 * 1024 * 1024;
    private const int MaxRetainedRollovers = 2; // api-.log + api-1.log + api-2.log = 3 files max
    private static readonly TimeSpan Utc7Offset = TimeSpan.FromHours(7);

    private readonly string _logDirectory;
    private readonly string _primaryLogPath;
    private readonly LogLevel _minLevel;
    private readonly object _writeLock = new();
    private readonly ConcurrentDictionary<string, RollingFileLogger> _loggers = new(StringComparer.Ordinal);

    public RollingFileLoggerProvider(string logDirectory, LogLevel minLevel = LogLevel.Information)
    {
        _logDirectory = logDirectory;
        _primaryLogPath = Path.Combine(logDirectory, "api-.log");
        _minLevel = minLevel;
        Directory.CreateDirectory(_logDirectory);
    }

    public ILogger CreateLogger(string categoryName) =>
        _loggers.GetOrAdd(categoryName, name => new RollingFileLogger(name, this));

    public void Dispose() => _loggers.Clear();

    internal bool IsEnabled(LogLevel logLevel) => logLevel >= _minLevel && logLevel != LogLevel.None;

    internal void WriteEntry(string categoryName, LogLevel logLevel, string message, Exception? exception)
    {
        var timestamp = DateTimeOffset.UtcNow.ToOffset(Utc7Offset)
            .ToString("yyyy-MM-dd HH:mm:ss.fff +07:00", CultureInfo.InvariantCulture);

        var levelTag = logLevel switch
        {
            LogLevel.Trace => "TRC",
            LogLevel.Debug => "DBG",
            LogLevel.Information => "INF",
            LogLevel.Warning => "WRN",
            LogLevel.Error => "ERR",
            LogLevel.Critical => "CRT",
            _ => "INF"
        };

        var sanitizedMsg = RedactSensitiveTokens(message);
        var sb = new StringBuilder();
        sb.Append('[').Append(timestamp).Append("] [").Append(levelTag).Append("] [")
          .Append(categoryName).Append("] ").AppendLine(sanitizedMsg);

        if (exception is not null)
        {
            sb.Append("  Exception: ").Append(exception.GetType().Name).Append(": ")
              .AppendLine(RedactSensitiveTokens(exception.Message));
        }

        var line = sb.ToString();

        lock (_writeLock)
        {
            Directory.CreateDirectory(_logDirectory);
            RotateIfNeeded();
            File.AppendAllText(_primaryLogPath, line, Encoding.UTF8);
        }
    }

    private void RotateIfNeeded()
    {
        if (!File.Exists(_primaryLogPath))
        {
            return;
        }

        var info = new FileInfo(_primaryLogPath);
        if (info.Length < MaxFileSizeBytes)
        {
            return;
        }

        var oldestPath = Path.Combine(_logDirectory, $"api-{MaxRetainedRollovers}.log");
        if (File.Exists(oldestPath))
        {
            File.Delete(oldestPath);
        }

        for (var i = MaxRetainedRollovers - 1; i >= 1; i--)
        {
            var src = Path.Combine(_logDirectory, $"api-{i}.log");
            var dst = Path.Combine(_logDirectory, $"api-{i + 1}.log");
            if (File.Exists(src))
            {
                File.Move(src, dst, overwrite: true);
            }
        }

        var firstArchive = Path.Combine(_logDirectory, "api-1.log");
        File.Move(_primaryLogPath, firstArchive, overwrite: true);
    }

    private static string RedactSensitiveTokens(string input)
    {
        if (string.IsNullOrEmpty(input))
        {
            return input;
        }

        var redacted = JwtRegex().Replace(input, "[REDACTED_JWT]");
        redacted = BearerRegex().Replace(redacted, "Bearer [REDACTED]");
        return redacted;
    }

    [GeneratedRegex(@"eyJ[A-Za-z0-9_\-]+\.[A-Za-z0-9_\-]+\.[A-Za-z0-9_\-]+", RegexOptions.CultureInvariant)]
    private static partial Regex JwtRegex();

    [GeneratedRegex(@"Bearer\s+[A-Za-z0-9\-._~+/]+=*", RegexOptions.IgnoreCase | RegexOptions.CultureInvariant)]
    private static partial Regex BearerRegex();

    private sealed class RollingFileLogger : ILogger
    {
        private readonly string _categoryName;
        private readonly RollingFileLoggerProvider _provider;

        public RollingFileLogger(string categoryName, RollingFileLoggerProvider provider)
        {
            _categoryName = categoryName;
            _provider = provider;
        }

        public IDisposable? BeginScope<TState>(TState state) where TState : notnull => null;

        public bool IsEnabled(LogLevel logLevel) => _provider.IsEnabled(logLevel);

        public void Log<TState>(
            LogLevel logLevel,
            EventId eventId,
            TState state,
            Exception? exception,
            Func<TState, Exception?, string> formatter)
        {
            if (!IsEnabled(logLevel))
            {
                return;
            }

            var message = formatter(state, exception);
            if (string.IsNullOrWhiteSpace(message) && exception is null)
            {
                return;
            }

            _provider.WriteEntry(_categoryName, logLevel, message, exception);
        }
    }
}
