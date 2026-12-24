import { EVENT } from "./codes.js";

const RADIANS = Math.PI / 180;

export class Sensors {
  constructor(say) {
    this.say = say;
    this.wanted = false;
    this.listening = null;
  }

  want(on) {
    this.wanted = on && typeof DeviceMotionEvent === "function";
    if (this.wanted) this.begin();
    else this.end();
    return this.wanted;
  }

  begin() {
    if (this.listening || DeviceMotionEvent.requestPermission) return;
    this.listen();
  }

  gesture() {
    if (!this.wanted || this.listening || this.asked || !DeviceMotionEvent.requestPermission)
      return;
    this.asked = true;
    DeviceMotionEvent.requestPermission().then(
      (answer) => answer === "granted" && this.wanted && this.listen(),
      () => {},
    );
  }

  listen() {
    this.listening = (e) => {
      const { rotationRate: turn, accelerationIncludingGravity: push } = e;
      if (turn?.beta !== null && turn?.beta !== undefined)
        this.tell(false, turn.beta * RADIANS, turn.gamma * RADIANS, turn.alpha * RADIANS);
      if (push?.x !== null && push?.x !== undefined) this.tell(true, push.x, push.y, push.z);
    };
    window.addEventListener("devicemotion", this.listening);
  }

  end() {
    if (this.listening) window.removeEventListener("devicemotion", this.listening);
    this.listening = null;
  }

  tell(push, x, y, z) {
    this.say(EVENT.sensed, (w) => {
      w.flag(push);
      w.f32(x);
      w.f32(y);
      w.f32(z);
    });
  }
}
