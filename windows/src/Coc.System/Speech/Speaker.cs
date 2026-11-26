using System.IO;
using System.Windows.Media;
using System.Windows.Threading;
using Coc.Core.Languages;
using Windows.Media.SpeechSynthesis;

namespace Coc.Platform.Speech;

/// <summary>
/// Windows 原生语音朗读（优先使用 WinRT OneCore 语音引擎，不可用时回退至 SAPI COM）。
/// </summary>
public sealed class Speaker
{
    public static Speaker Shared { get; } = new();

    private MediaPlayer? _player;
    private string? _tempAudioPath;
    private CancellationTokenSource? _synthCts;
    private string? _speakingId;

    public string? SpeakingId
    {
        get => _speakingId;
        private set
        {
            if (_speakingId == value) return;
            _speakingId = value;
            SpeakingChanged?.Invoke(value);
        }
    }

    public event Action<string?>? SpeakingChanged;

    private Speaker() { }

    public void Toggle(string text, Language language, string id)
    {
        if (string.IsNullOrWhiteSpace(text)) return;

        if (SpeakingId is not null)
        {
            var same = SpeakingId == id;
            Stop();
            if (same) return;
        }

        SpeakingId = id;
        var cts = new CancellationTokenSource();
        _synthCts = cts;
        var dispatcher = Dispatcher.CurrentDispatcher;

        _ = Task.Run(async () =>
        {
            try
            {
                var wavPath = await SynthesizeToTempWavAsync(text, language, cts.Token).ConfigureAwait(false);
                if (cts.IsCancellationRequested || wavPath is null)
                {
                    TryDeleteFile(wavPath);
                    return;
                }

                dispatcher.Invoke(() =>
                {
                    if (cts.IsCancellationRequested)
                    {
                        TryDeleteFile(wavPath);
                        return;
                    }
                    PlayFile(wavPath, id);
                });
            }
            catch
            {
                dispatcher.Invoke(() =>
                {
                    if (SpeakingId == id) SpeakingId = null;
                });
            }
        }, cts.Token);
    }

    public void Stop()
    {
        _synthCts?.Cancel();
        _synthCts?.Dispose();
        _synthCts = null;

        if (_player is not null)
        {
            try
            {
                _player.Stop();
                _player.Close();
            }
            catch
            {
            }
            _player = null;
        }

        TryDeleteFile(_tempAudioPath);
        _tempAudioPath = null;
        SpeakingId = null;
    }

    private void PlayFile(string wavPath, string id)
    {
        TryDeleteFile(_tempAudioPath);
        _tempAudioPath = wavPath;

        var player = new MediaPlayer();
        player.MediaEnded += (_, _) =>
        {
            if (SpeakingId == id) Stop();
        };
        player.MediaFailed += (_, _) =>
        {
            if (SpeakingId == id) Stop();
        };
        _player = player;
        player.Open(new Uri(wavPath));
        player.Play();
    }

    private static async Task<string?> SynthesizeToTempWavAsync(string text, Language language, CancellationToken ct)
    {
        using var synth = new SpeechSynthesizer();
        var targetCode = language.SpeechCode();
        var prefix = targetCode.Split('-')[0];

        var voice = SpeechSynthesizer.AllVoices.FirstOrDefault(v =>
                v.Language.Equals(targetCode, StringComparison.OrdinalIgnoreCase))
            ?? SpeechSynthesizer.AllVoices.FirstOrDefault(v =>
                v.Language.StartsWith(prefix + "-", StringComparison.OrdinalIgnoreCase) ||
                v.Language.Equals(prefix, StringComparison.OrdinalIgnoreCase));

        if (voice is not null)
        {
            synth.Voice = voice;
        }

        using var stream = await synth.SynthesizeTextToStreamAsync(text);
        if (ct.IsCancellationRequested) return null;

        var tempPath = Path.Combine(Path.GetTempPath(), $"coc-tts-{Guid.NewGuid():N}.wav");
        await using var input = stream.AsStreamForRead();
        await using var output = File.Create(tempPath);
        await input.CopyToAsync(output, ct).ConfigureAwait(false);
        return tempPath;
    }

    private static void TryDeleteFile(string? path)
    {
        if (string.IsNullOrEmpty(path)) return;
        try
        {
            if (File.Exists(path)) File.Delete(path);
        }
        catch
        {
        }
    }
}
