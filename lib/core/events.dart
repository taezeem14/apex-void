abstract interface class _ClearableChannel {
  void clear();
}

/// Callback invoked when an event of type [T] is dispatched.
typedef EventListener<T> = void Function(T event);

/// Fixed-capacity, zero-allocation typed event channel.
///
/// Backing storage is pre-allocated once at construction. Dispatching events
/// iterates by index without allocating iterators or temporary lists. Removing
/// listeners during dispatch marks slots empty and compacts cleanly once the
/// outermost [emit] call finishes.
final class EventChannel<T> implements _ClearableChannel {
  /// Creates a channel holding at most [capacity] concurrent listeners.
  EventChannel({this.capacity = defaultCapacity})
    : assert(capacity > 0, 'capacity must be positive'),
      _listeners = List<EventListener<T>?>.filled(capacity, null);

  /// Default fixed listener capacity per channel.
  static const int defaultCapacity = 16;

  /// Maximum number of simultaneous listeners allowed on this channel.
  final int capacity;

  final List<EventListener<T>?> _listeners;
  int _length = 0;
  int _activeCount = 0;
  int _emitDepth = 0;
  bool _needsCompaction = false;

  /// Number of active registered listeners.
  int get listenerCount => _activeCount;

  /// Whether at least one active listener is registered.
  bool get hasListeners => _activeCount > 0;

  /// Whether the backing buffer cannot accept additional listeners before
  /// compaction or removal.
  bool get isFull => _length >= capacity && _activeCount >= capacity;

  /// Registers [listener] if not already present and capacity permits.
  ///
  /// Returns `true` if the listener is registered after this call, or `false`
  /// if the fixed buffer is full.
  bool addListener(EventListener<T> listener) {
    for (var i = 0; i < _length; i++) {
      if (_listeners[i] == listener) {
        return true;
      }
    }

    if (_emitDepth == 0 && _needsCompaction) {
      _compact();
    }

    if (_length < capacity) {
      _listeners[_length] = listener;
      _length++;
      _activeCount++;
      return true;
    }

    return false;
  }

  /// Unregisters [listener] if present.
  ///
  /// Returns `true` when the listener was found and removed.
  bool removeListener(EventListener<T> listener) {
    for (var i = 0; i < _length; i++) {
      if (_listeners[i] == listener) {
        _listeners[i] = null;
        _activeCount--;
        _needsCompaction = true;
        if (_emitDepth == 0) {
          _compact();
        }
        return true;
      }
    }
    return false;
  }

  /// Dispatches [event] synchronously to all active listeners.
  ///
  /// Zero allocations are performed during dispatch. Listeners added after
  /// [emit] begins are excluded from the current pass.
  void emit(T event) {
    final snapshotLength = _length;
    if (snapshotLength == 0 || _activeCount == 0) {
      return;
    }

    _emitDepth++;
    try {
      for (var i = 0; i < snapshotLength; i++) {
        final listener = _listeners[i];
        if (listener != null) {
          listener(event);
        }
      }
    } finally {
      _emitDepth--;
      if (_emitDepth == 0 && _needsCompaction) {
        _compact();
      }
    }
  }

  /// Removes all registered listeners without reallocating storage.
  @override
  void clear() {
    for (var i = 0; i < _length; i++) {
      _listeners[i] = null;
    }
    _length = 0;
    _activeCount = 0;
    _needsCompaction = false;
  }

  void _compact() {
    var writeIndex = 0;
    for (var readIndex = 0; readIndex < _length; readIndex++) {
      final listener = _listeners[readIndex];
      if (listener != null) {
        if (writeIndex != readIndex) {
          _listeners[writeIndex] = listener;
          _listeners[readIndex] = null;
        }
        writeIndex++;
      }
    }
    _length = writeIndex;
    _needsCompaction = false;
  }
}

/// Lightweight registry of pre-allocated, strictly typed [EventChannel]s.
///
/// Systems register event types once during startup. Hot-loop [emit] calls
/// look up the pre-allocated channel directly without allocating closures,
/// subscriptions, or temporary collections.
final class TypedEventBus {
  /// Creates an event bus with default per-channel listener capacity.
  TypedEventBus({this.defaultChannelCapacity = EventChannel.defaultCapacity})
    : assert(
        defaultChannelCapacity > 0,
        'defaultChannelCapacity must be positive',
      );

  /// Capacity applied when registering a channel without an explicit override.
  final int defaultChannelCapacity;

  final Map<Type, _ClearableChannel> _channels = <Type, _ClearableChannel>{};

  /// Registers and returns the fixed-capacity channel for event type [T].
  EventChannel<T> register<T>({int? capacity}) {
    final existing = _channels[T];
    if (existing != null) {
      return existing as EventChannel<T>;
    }
    final channel = EventChannel<T>(
      capacity: capacity ?? defaultChannelCapacity,
    );
    _channels[T] = channel;
    return channel;
  }

  /// Returns the registered channel for [T], or `null` if not registered.
  EventChannel<T>? channelFor<T>() {
    final existing = _channels[T];
    return existing == null ? null : existing as EventChannel<T>;
  }

  /// Subscribes [listener] to [T], registering the channel if needed.
  bool subscribe<T>(EventListener<T> listener) {
    return register<T>().addListener(listener);
  }

  /// Unsubscribes [listener] from [T] if the channel exists.
  bool unsubscribe<T>(EventListener<T> listener) {
    final channel = channelFor<T>();
    return channel != null && channel.removeListener(listener);
  }

  /// Dispatches [event] to listeners registered for exact type [T].
  void emit<T>(T event) {
    channelFor<T>()?.emit(event);
  }

  /// Clears listeners across all registered channels without freeing storage.
  void clear() {
    for (final channel in _channels.values) {
      channel.clear();
    }
  }
}
