/// Supported player steering/control schemes.
enum ControlScheme {
  /// On-screen touch buttons or virtual steering controls.
  touch,

  /// Device accelerometer tilt steering.
  tilt,

  /// Physical gamepad or keyboard input.
  gamepad,
}

/// Mutable, zero-allocation per-frame driver control state.
final class VehicleInput {
  /// Creates an input struct initialized to neutral values.
  VehicleInput({
    this.throttle = 0.0,
    this.brake = 0.0,
    this.steer = 0.0,
    this.handbrake = false,
    this.nitro = false,
    this.shiftUp = false,
    this.shiftDown = false,
    this.resetPressed = false,
  });

  /// Throttle pedal position in `[0.0, 1.0]`.
  double throttle;

  /// Brake/reverse pedal position in `[0.0, 1.0]`.
  double brake;

  /// Steering axis in `[-1.0, +1.0]` (`-1.0` = left, `+1.0` = right).
  double steer;

  /// Rear-axle handbrake lock input for initiating drifts.
  bool handbrake;

  /// Nitro boost trigger.
  bool nitro;

  /// One-shot manual upshift request.
  bool shiftUp;

  /// One-shot manual downshift request.
  bool shiftDown;

  /// One-shot vehicle reset request.
  bool resetPressed;

  /// Resets all axes and buttons to neutral.
  void clear() {
    throttle = 0.0;
    brake = 0.0;
    steer = 0.0;
    handbrake = false;
    nitro = false;
    shiftUp = false;
    shiftDown = false;
    resetPressed = false;
  }

  /// Copies all values from [other] without allocating.
  void copyFrom(VehicleInput other) {
    throttle = other.throttle;
    brake = other.brake;
    steer = other.steer;
    handbrake = other.handbrake;
    nitro = other.nitro;
    shiftUp = other.shiftUp;
    shiftDown = other.shiftDown;
    resetPressed = other.resetPressed;
  }

  /// Sanitizes and clamps continuous axes to valid ranges.
  void clampInputs() {
    throttle = throttle.isFinite ? throttle.clamp(0.0, 1.0) : 0.0;
    brake = brake.isFinite ? brake.clamp(0.0, 1.0) : 0.0;
    steer = steer.isFinite ? steer.clamp(-1.0, 1.0) : 0.0;
  }
}

/// Mutable driver-assist configuration flags.
final class VehicleAssists {
  /// Creates driver assists with arcade-friendly defaults enabled.
  VehicleAssists({
    this.abs = true,
    this.tractionControl = true,
    this.steeringHelp = true,
    this.autoGearbox = true,
    this.damageEnabled = true,
  });

  /// Anti-lock braking assistance to avoid wheel lockup under hard braking.
  bool abs;

  /// Reduces wheelspin on corner exit and low-grip surfaces.
  bool tractionControl;

  /// Gentle counter-steer stabilization during slides and drifts.
  bool steeringHelp;

  /// Automatic forward/reverse gear shifting.
  bool autoGearbox;

  /// Enables chassis zone damage accumulation on impacts.
  bool damageEnabled;
}
