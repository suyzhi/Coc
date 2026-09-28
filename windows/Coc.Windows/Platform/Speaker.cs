using System.Globalization;
using System.Speech.Synthesis;
using Coc.Core;

namespace Coc.Platform;

/// <summary>对应 macOS 的 AVSpeechSynthesizer，这里用系统 SAPI 朗读。</summary>
public sealed class Speaker
{
    public static Speaker Shared { get; } = new();

    private SpeechSynthesizer? _synth;
    private readonly object _gate = new();

    public string? SpeakingId { get; private set; }

    public event Action? StateChanged;

    private Speaker() { }

    public void Toggle(string text, Language language, string id)
    {
        lock (_gate)
        {
            try
            {
                EnsureSynth();
                if (_synth!.State == SynthesizerState.Speaking)
                {
                    var same = SpeakingId == id;
                    _synth.SpeakAsyncCancelAll();
                    SetSpeaking(null);
                    if (same) return;
                }
                SelectVoice(language);
                SetSpeaking(id);
                _synth.SpeakAsync(text);
            }
            catch (Exception ex)
            {
                Log.Warn("朗读失败：" + ex.Message);
                SetSpeaking(null);
            }
        }
    }

    public void Stop()
    {
        lock (_gate)
        {
            try
            {
                _synth?.SpeakAsyncCancelAll();
            }
            catch { }
            SetSpeaking(null);
        }
    }

    private void EnsureSynth()
    {
        if (_synth is not null) return;
        _synth = new SpeechSynthesizer { Rate = 0 };
        _synth.SpeakCompleted += (_, _) => SetSpeaking(null);
    }

    private void SelectVoice(Language language)
    {
        if (_synth is null) return;
        try
        {
            var culture = CultureInfo.GetCultureInfo(language.SpeechCode());
            _synth.SelectVoiceByHints(VoiceGender.NotSet, VoiceAge.NotSet, 0, culture);
        }
        catch
        {
            // 没有对应语言的语音就沿用当前语音
        }
    }

    private void SetSpeaking(string? id)
    {
        SpeakingId = id;
        StateChanged?.Invoke();
    }
}
