extends Node
## Game audio. The private mixer follows this scene's lifetime.

const Bank := preload("res://audio/Bank.gd")
const MAX_VOICES := 42
const PAN_STEPS := 4  # Four positions each side of the central weapon channel.
const UI_CUES := ["menu", "select", "win", "death"]
const TIMED := ["mace", "chop", "kick", "pull", "push", "lockUp"]
const PROJECTILE_LIMITS := {"cinder": 5, "whizz": 2}

class Voice:
    extends AudioStreamPlayer
    var cue: String
    var started: int

@onready var _yard: AudioStreamPlayer = $Yard
@onready var _score: AudioStreamPlayer = $Score
@onready var _effects: Node = $Effects

var _voices: Array[Voice] = []
var _last: Dictionary[String, int] = {}
var _buses: Array[StringName] = []
var _positions: Array[StringName] = []
var _fx_bus: StringName
var _rng := RandomNumberGenerator.new()
var _fx := 0.8
var _music := 0.5
var _playing := false
var _combat := false
var _inside := false
var _yard_gain := 0.0
var _score_gain := 0.0


func _ready() -> void:
    _setup_mixer()
    levels(_fx, _music)


func levels(fx: float, music: float) -> void:
    _fx = clampf(fx, 0.0, 1.0)
    _music = clampf(music, 0.0, 1.0)
    if not _fx_bus.is_empty():
        AudioServer.set_bus_volume_linear(AudioServer.get_bus_index(_fx_bus), _fx)


func ambience(playing: bool, combat: bool, inside: bool) -> void:
    _combat = combat
    _inside = inside
    if _playing == playing:
        return
    _playing = playing
    if playing:
        for loop: AudioStreamPlayer in [_yard, _score]:
            if loop.stream_paused:
                loop.stream_paused = false
            elif not loop.playing:
                loop.play()
    else:
        for voice in _voices:
            if voice.playing and voice.cue not in UI_CUES:
                voice.stop()


func _process(delta: float) -> void:
    if not _playing and (_yard.stream_paused or not _yard.playing):
        return
    if _playing:
        var yard_target := _fx * (0.21 if _inside else 0.54)
        var score_target := _music * 0.60 * (1.0 if _combat else 0.18)
        _yard_gain = lerpf(_yard_gain, yard_target, 1.0 - exp(-6.0 * delta))
        _score_gain = lerpf(_score_gain, score_target, 1.0 - exp(-2.9 * delta))
    else:
        _yard_gain = move_toward(_yard_gain, 0.0, 3.5 * delta)
        _score_gain = move_toward(_score_gain, 0.0, 3.5 * delta)
    _yard.volume_linear = _yard_gain
    _score.volume_linear = _score_gain
    if not _playing and _yard_gain == 0.0 and _score_gain == 0.0:
        _yard.stream_paused = true
        _score.stream_paused = true


## End a play session. Use ambience(false, false, false) for a resumable pause.
func stop_all() -> void:
    _playing = false
    _score_gain = 0.0
    _yard_gain = 0.0
    for loop: AudioStreamPlayer in [_yard, _score]:
        loop.stop()
        loop.volume_linear = 0.0
    for voice in _voices:
        voice.stop()
    _last.clear()


func play(key: String, gain: float = 1.0, pan: float = 0.0) -> void:
    if gain <= 0.0 or _fx == 0.0 or not Bank.SAMPLES.has(key):
        return
    var now := Time.get_ticks_usec()
    var projectile := PROJECTILE_LIMITS.has(key)
    if not projectile:
        var gap := 43000 if key in ["hit", "ricochet", "head"] else 11000
        if now - _last.get(key, -100000) < gap:
            return
        _last[key] = now

    # Reuse idle players, then steal the oldest sound if the pool is full.
    var slot: Voice
    var oldest: Voice
    var overlap := 0
    for voice in _voices:
        if not voice.playing:
            slot = voice
            if not projectile:
                break
        elif projectile and voice.cue == key:
            overlap += 1
            if overlap >= PROJECTILE_LIMITS[key]:
                return
        if oldest == null or voice.started < oldest.started:
            oldest = voice
    if slot == null:
        if _voices.size() < MAX_VOICES:
            slot = Voice.new()
            _effects.add_child(slot)
            _voices.append(slot)
        else:
            slot = oldest
            slot.stop()

    var spread := 0.075
    if key in TIMED:
        spread = 0.0
    elif key in UI_CUES:
        spread = 0.025
    elif key in ["step", "flame", "hit"]:
        spread = 0.155
    var variant := _rng.randi_range(0, Bank.VARIANTS.get(key, 1) - 1)
    var sample_key := key + str(variant) if variant else key
    slot.cue = key
    slot.started = now
    slot.stream = Bank.SAMPLES[sample_key]
    slot.pitch_scale = _rng.randf_range(1.0 - spread, 1.0 + spread)
    slot.volume_linear = minf(gain, 1.5) / sqrt(1.0 + overlap)
    slot.bus = _positions[PAN_STEPS + roundi(clampf(pan, -1.0, 1.0) * PAN_STEPS)]
    slot.play()


func _add_bus(label: String, destination: StringName) -> int:
    var index := AudioServer.bus_count
    var bus_name := StringName("Crimson %s %d" % [label, get_instance_id()])
    AudioServer.add_bus()
    AudioServer.set_bus_name(index, bus_name)
    AudioServer.set_bus_send(index, destination)
    _buses.append(bus_name)
    return index


func _setup_mixer() -> void:
    # Route only this game's audio through the limiter. Other scenes and the
    # project's Master bus are left untouched when Sound is unloaded.
    var mix := _add_bus("Mix", &"Master")
    var main := AudioServer.get_bus_name(mix)
    var limiter := AudioEffectHardLimiter.new()
    limiter.ceiling_db = -1.5
    limiter.release = 0.08
    AudioServer.add_bus_effect(mix, limiter)
    _score.bus = main
    _yard.bus = main

    var effects := _add_bus("Effects", main)
    _fx_bus = AudioServer.get_bus_name(effects)
    var compressor := AudioEffectCompressor.new()
    compressor.threshold = -11.0
    compressor.ratio = 7.0
    compressor.attack_us = 1000.0
    compressor.release_ms = 117.0
    AudioServer.add_bus_effect(effects, compressor)
    for position in range(-PAN_STEPS, PAN_STEPS + 1):
        if position == 0:
            _positions.append(_fx_bus)
            continue
        var channel := _add_bus("Pan %d" % position, _fx_bus)
        var panner := AudioEffectPanner.new()
        panner.pan = float(position) / PAN_STEPS
        AudioServer.add_bus_effect(channel, panner)
        _positions.append(AudioServer.get_bus_name(channel))


func _exit_tree() -> void:
    stop_all()
    for i in range(_buses.size() - 1, -1, -1):
        var index := AudioServer.get_bus_index(_buses[i])
        if index > 0:
            AudioServer.remove_bus(index)
