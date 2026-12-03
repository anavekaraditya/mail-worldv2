import Phaser from 'phaser';

const WIDTH = 1280, HEIGHT = 720;
const C = { floor: 0xe9b95d, edge: 0x71805b, wall: 0xf5e2ba, wood: 0xb97642, woodDark: 0x704a31, screen: 0x83cbd1, mint: 0x9dbe94, ink: 0x55463a, paper: 0xfff6df };
const positions = { manager: [660, 351], finance: [910, 385], calendar: [484, 304], tasks: [770, 519], applications: [414, 462] };
const routes = { manager: [[660, 351], [617, 379], [687, 386]], finance: [[910, 385], [870, 414], [930, 418]], calendar: [[484, 304], [525, 325], [462, 334]], tasks: [[770, 519], [817, 488], [751, 484]], applications: [[414, 462], [455, 488], [378, 496]] };
const people = {
  manager: { top: 0xd9715f, skin: 0xe5a47c, hair: 0x543d31, kind: 'wave' },
  finance: { top: 0xd7a940, skin: 0x75452e, hair: 0x292423, kind: 'curl' },
  calendar: { top: 0x65aaa7, skin: 0xb86e49, hair: 0x2f2824, kind: 'bob' },
  tasks: { top: 0xb887c0, skin: 0xf0c097, hair: 0xe0ae58, kind: 'bun' },
  applications: { top: 0x789f78, skin: 0xcb825a, hair: 0x332720, kind: 'side' },
  you: { top: 0xe07e68, skin: 0xc57d59, hair: 0x4b3128, kind: 'bob' },
  courier: { top: 0x557f93, skin: 0xd79667, hair: 0x3b3029, kind: 'cap', courier: true }
};

function poly(g, points, color, alpha = 1) { g.fillStyle(color, alpha); g.fillPoints(points, true); }
function box(g, x, y, w, h, top, left = C.woodDark, right = 0x96623e) {
  poly(g, [{ x, y }, { x: x + w, y: y + h * .43 }, { x, y: y + h * .86 }, { x: x - w, y: y + h * .43 }], top);
  poly(g, [{ x: x - w, y: y + h * .43 }, { x, y: y + h * .86 }, { x, y: y + h * 1.58 }, { x: x - w, y: y + h * 1.15 }], left);
  poly(g, [{ x, y: y + h * .86 }, { x: x + w, y: y + h * .43 }, { x: x + w, y: y + h * 1.15 }, { x, y: y + h * 1.58 }], right);
}
function plant(g, x, y, scale = 1) {
  g.fillStyle(0xc79561); g.fillEllipse(x, y + 7 * scale, 24 * scale, 11 * scale); g.fillStyle(0x9c764f); g.fillEllipse(x, y + 10 * scale, 17 * scale, 6 * scale);
  [[-8, -11], [0, -17], [8, -10], [-3, -4], [6, -3]].forEach(([dx, dy]) => { g.fillStyle(0x5d8b58); g.fillEllipse(x + dx * scale, y + dy * scale, 11 * scale, 23 * scale); });
}
function desk(g, x, y, accent = 0x698f85) {
  box(g, x, y, 82, 32, C.wood, 0x735039, 0x9a603b);
  g.fillStyle(0xe2bb91); g.fillRect(x - 57, y + 31, 8, 29); g.fillRect(x + 49, y + 31, 8, 29);
  g.fillStyle(0x414542); g.fillRoundedRect(x - 17, y - 17, 34, 20, 2); g.fillStyle(C.screen); g.fillRoundedRect(x - 14, y - 15, 28, 15, 2); g.lineStyle(1, 0x47777d); g.strokeRoundedRect(x - 14, y - 15, 28, 15, 2); g.fillStyle(0x46413c); g.fillRect(x - 2, y + 1, 4, 13); g.fillEllipse(x, y + 15, 21, 5);
  g.fillStyle(0x51463e); g.fillRoundedRect(x + 24, y + 6, 19, 4, 2); g.fillStyle(accent); g.fillCircle(x + 48, y + 7, 5); g.fillStyle(0xf3e3c5); g.fillRect(x - 49, y + 5, 18, 10); g.lineStyle(1, 0xc8a377); g.strokeRect(x - 49, y + 5, 18, 10);
}
function chair(g, x, y, color = 0x6f927d) {
  g.fillStyle(0x425148); g.fillEllipse(x, y + 17, 25, 6); g.fillRect(x - 2, y + 1, 4, 18); g.fillStyle(0x2f3933); g.fillRect(x - 12, y + 19, 24, 2);
  g.fillStyle(color); g.fillEllipse(x, y - 1, 23, 16); g.fillRoundedRect(x - 12, y - 15, 24, 22, 5);
}
function bookcase(g, x, y) {
  g.fillStyle(0x6f4931); g.fillRect(x - 7, y - 8, 176, 151); g.fillStyle(0xa46b42); g.fillRect(x, y, 162, 138);
  for (let row = 0; row < 3; row++) { g.fillStyle(0x714730); g.fillRect(x + 5, y + 40 + row * 42, 152, 5); }
  for (let col = 0; col < 4; col++) g.fillRect(x + 38 + col * 39, y + 4, 4, 134);
  const colors = [0xd87963, 0x78b4b4, 0xe0b250, 0x9b78aa, 0x6f9e7b];
  for (let row = 0; row < 3; row++) for (let col = 0; col < 16; col++) { const px = x + 8 + (col % 4) * 39 + (col % 3) * 7, py = y + 12 + row * 42; g.fillStyle(colors[(col + row) % colors.length]); g.fillRect(px, py, 6, 24); }
  plant(g, x + 145, y - 4, .48); g.fillStyle(0xc9995c); g.fillRect(x + 90, y - 18, 25, 12);
}
function windows(g) {
  for (let i = 0; i < 3; i++) { const x = 182 + i * 94, y = 261 - i * 40; poly(g, [{ x, y }, { x: x + 71, y: y - 30 }, { x: x + 71, y: y + 48 }, { x, y: y + 78 }], 0x6aa8b4); poly(g, [{ x: x + 4, y: y + 2 }, { x: x + 67, y: y - 25 }, { x: x + 67, y: y + 19 }, { x: x + 4, y: y + 47 }], 0x99d9df); g.lineStyle(3, 0x705248); g.strokePoints([{ x, y }, { x: x + 71, y: y - 30 }, { x: x + 71, y: y + 48 }, { x, y: y + 78 }], true); }
}
function whiteboard(g, x, y) { g.fillStyle(0x8f7e6b); g.fillRoundedRect(x, y, 136, 65, 4); g.fillStyle(0xe9e7d6); g.fillRect(x + 5, y + 5, 126, 55); [[24, 18], [56, 14], [93, 20], [38, 39], [82, 40]].forEach(([dx, dy], i) => { g.fillStyle([0xe2b855, 0xd87568, 0x91b7a4][i % 3]); g.fillRect(x + dx, y + dy, 15, 17); g.fillStyle(0xffffff); g.fillRect(x + dx + 2, y + dy + 3, 11, 7); }); }
function meetingTable(g, x, y) { box(g, x, y, 102, 39, 0xc88650, 0x805138, 0xa6663f); [[-67, 28], [-18, 49], [38, 29], [71, 3]].forEach(([dx, dy], i) => chair(g, x + dx, y + dy, i % 2 ? 0x83a69a : 0x98b8aa)); plant(g, x, y - 3, .35); }
function door(g, x, y) { g.fillStyle(0x754c34); g.fillRoundedRect(x, y, 72, 130, 3); g.fillStyle(0xc88a54); g.fillRoundedRect(x + 5, y + 5, 62, 120, 2); g.fillStyle(0x91d2db); g.fillRoundedRect(x + 14, y + 17, 42, 67, 1); g.fillStyle(0x564239); g.fillCircle(x + 58, y + 97, 3); g.fillStyle(0x7b624d); g.fillEllipse(x + 36, y + 133, 82, 14); }

function avatar(scene, id, x, y, style, scale = 1) {
  const container = scene.add.container(x, y); const g = scene.add.graphics();
  const s = style.skin, h = style.hair, top = style.top;
  g.fillStyle(0x3d332c, .18); g.fillEllipse(0, 24, 32, 10);
  g.fillStyle(0x403b37); g.fillRoundedRect(-10, 20, 7, 13, 2); g.fillRoundedRect(3, 20, 7, 13, 2); g.fillStyle(0x2f2c2a); g.fillEllipse(-7, 33, 10, 4); g.fillEllipse(7, 33, 10, 4);
  g.fillStyle(top); g.fillRoundedRect(-14, -1, 28, 25, 8); g.fillStyle(s); g.fillCircle(-15, 7, 6); g.fillCircle(15, 7, 6); g.fillStyle(0xf2d2af); g.fillRoundedRect(-3, -1, 6, 6, 1);
  g.fillStyle(s); g.fillCircle(0, -14, 13); g.fillStyle(h);
  if (style.kind === 'curl') { [-8, -2, 4, 9].forEach((dx, i) => g.fillCircle(dx, -23 + (i % 2) * 2, 7)); }
  else if (style.kind === 'bun') { g.fillCircle(5, -29, 8); g.fillCircle(-4, -24, 10); }
  else if (style.kind === 'bob') { g.fillCircle(-6, -22, 10); g.fillCircle(5, -22, 10); g.fillRoundedRect(-12, -17, 7, 18, 3); g.fillRoundedRect(5, -17, 7, 18, 3); }
  else if (style.kind === 'side') { g.fillCircle(-4, -24, 11); g.fillRoundedRect(-12, -22, 21, 8, 4); g.fillTriangle(-9, -17, 8, -22, 5, -7); }
  else if (style.kind === 'cap') { g.fillStyle(0x5e8a73); g.fillEllipse(0, -25, 25, 10); g.fillRect(-4, -27, 11, 7); g.fillEllipse(9, -20, 12, 4); }
  else { g.fillCircle(0, -24, 13); g.fillTriangle(-12, -20, 13, -24, 9, -12); }
  g.fillStyle(0x49362f); g.fillCircle(-4, -13, 1.3); g.fillCircle(5, -13, 1.3); g.lineStyle(1, 0xaa674e); g.beginPath(); g.arc(0, -8, 4, .15, 2.9); g.strokePath();
  if (style.courier) { g.lineStyle(3, 0x563d2f); g.beginPath(); g.moveTo(-11, -2); g.lineTo(9, 21); g.strokePath(); g.fillStyle(C.paper); g.fillRoundedRect(11, 3, 11, 9, 2); }
  const label = scene.add.text(0, -49, id.toUpperCase(), { fontFamily: 'DM Mono', fontSize: '8px', fontStyle: 'bold', color: '#fff9e8', stroke: '#5b483a', strokeThickness: 2 }).setOrigin(.5);
  container.add([g, label]); container.setScale(scale); container.setDepth(y); container.setSize(40, 66); container.setInteractive(new Phaser.Geom.Rectangle(-20, -35, 40, 70), Phaser.Geom.Rectangle.Contains); return container;
}

class Mailroom extends Phaser.Scene {
  constructor() { super('mailroom'); this.agents = []; this.flow = null; this.playerTarget = null; }
  create() {
    this.drawRoom(); this.createPeople(); this.input.on('pointerdown', (pointer) => this.setPlayerTarget(pointer.x, pointer.y)); this.cursors = this.input.keyboard.createCursorKeys(); this.keys = this.input.keyboard.addKeys('W,A,S,D');
    this.time.delayedCall(1800, () => this.startDelivery()); this.time.addEvent({ delay: 15000, loop: true, callback: () => this.startDelivery() });
    window.addEventListener('mailroom:route', () => this.startDelivery());
    window.addEventListener('mailroom:walkTo', (event) => { const agent = this.agents.find((item) => item.id === event.detail); if (!agent) return; this.playerArrival = agent.id; this.setPlayerTarget(agent.x - 36, agent.y + 34); });
  }
  drawRoom() {
    const g = this.add.graphics(); g.fillStyle(0xb99c86); g.fillRect(0, 0, WIDTH, HEIGHT);
    poly(g, [{ x: 105, y: 448 }, { x: 641, y: 678 }, { x: 1175, y: 448 }, { x: 642, y: 216 }], C.floor); poly(g, [{ x: 105, y: 448 }, { x: 641, y: 678 }, { x: 641, y: 709 }, { x: 105, y: 479 }], C.edge); poly(g, [{ x: 641, y: 678 }, { x: 1175, y: 448 }, { x: 1175, y: 479 }, { x: 641, y: 709 }], 0x566747);
    poly(g, [{ x: 105, y: 448 }, { x: 642, y: 216 }, { x: 642, y: 38 }, { x: 105, y: 268 }], C.wall); poly(g, [{ x: 642, y: 216 }, { x: 1175, y: 448 }, { x: 1175, y: 267 }, { x: 642, y: 38 }], 0xf0d6aa); g.lineStyle(6, 0xfff8e7, .9); g.strokePoints([{ x: 105, y: 268 }, { x: 642, y: 38 }, { x: 1175, y: 267 }], false);
    windows(g); whiteboard(g, 557, 155); bookcase(g, 786, 148); door(g, 1040, 243); plant(g, 190, 425, .72); plant(g, 995, 367, .62); plant(g, 723, 226, .72); plant(g, 1070, 402, .52); meetingTable(g, 425, 486);
    [[660, 351, 0x719b8c], [910, 385, 0xc6a56f], [484, 304, 0x7997ad], [770, 519, 0xaa91bd], [414, 462, 0x7da580]].forEach(([x, y, a]) => desk(g, x, y, a)); [[611, 395], [857, 426], [444, 343], [730, 544], [371, 499]].forEach(([x, y], i) => chair(g, x, y, [0x6c927c, 0x7fa3a3, 0x7c8fa3][i % 3]));
    this.add.text(642, 103, 'THE MAILROOM', { fontFamily: 'DM Mono', fontSize: '11px', fontStyle: 'bold', color: '#8c6749' }).setOrigin(.5).setDepth(1000);
  }
  createPeople() {
    Object.entries(positions).forEach(([id, [x, y]]) => { const agent = avatar(this, id, x, y, people[id], .84); agent.id = id; agent.route = routes[id]; agent.routeIndex = 0; agent.pause = Phaser.Math.Between(100, 1500); agent.on('pointerdown', () => window.dispatchEvent(new CustomEvent('mailroom:desk', { detail: id }))); this.agents.push(agent); });
    this.player = avatar(this, 'you', 745, 560, people.you, .94); this.courier = avatar(this, 'courier', 1090, 355, people.courier, .88); this.courier.visible = false;
  }
  setPlayerTarget(x, y) { this.playerTarget = { x: Phaser.Math.Clamp(x, 180, 1070), y: Phaser.Math.Clamp(y, 230, 620) }; window.dispatchEvent(new Event('mailroom:move')); }
  moveTo(object, target, speed, delta) { const distance = Phaser.Math.Distance.Between(object.x, object.y, target.x, target.y); if (distance < 3) return true; const angle = Phaser.Math.Angle.Between(object.x, object.y, target.x, target.y); object.x += Math.cos(angle) * speed * delta / 1000; object.y += Math.sin(angle) * speed * delta / 1000; object.setDepth(object.y); return false; }
  startDelivery() { if (this.flow) return; this.flow = 'courier'; this.courier.visible = true; this.courier.setPosition(1090, 355).setDepth(355); this.courierTarget = { x: 660, y: 383 }; window.dispatchEvent(new CustomEvent('mailroom:status', { detail: { title: 'Courier is arriving', copy: 'New mail at the door', badge: '…' } })); }
  routeMail() { this.flow = 'mail'; const g = this.add.graphics(); g.fillStyle(C.paper); g.fillRoundedRect(-16, -11, 32, 22, 4); g.lineStyle(2, 0xc87968); g.strokeRoundedRect(-16, -11, 32, 22, 4); g.lineBetween(-14, -8, 0, 2); g.lineBetween(0, 2, 14, -8); this.mail = this.add.container(660, 383, [g]).setDepth(383); this.mail.progress = 0; this.time.delayedCall(550, () => { this.courierTarget = { x: 1090, y: 355 }; this.flow = 'returning'; }); }
  update(_, delta) {
    this.agents.forEach((agent) => { agent.pause -= delta; if (agent.pause > 0) return; const point = agent.route[(agent.routeIndex + 1) % agent.route.length]; if (this.moveTo(agent, { x: point[0], y: point[1] }, 25, delta)) { agent.routeIndex = (agent.routeIndex + 1) % agent.route.length; agent.pause = 1000 + Math.random() * 1500; } });
    let dx = 0, dy = 0; if (this.cursors.left.isDown || this.keys.A.isDown) dx = -1; if (this.cursors.right.isDown || this.keys.D.isDown) dx = 1; if (this.cursors.up.isDown || this.keys.W.isDown) dy = -1; if (this.cursors.down.isDown || this.keys.S.isDown) dy = 1; if (dx || dy) this.playerTarget = { x: Phaser.Math.Clamp(this.player.x + dx * 105 * delta / 1000, 180, 1070), y: Phaser.Math.Clamp(this.player.y + dy * 105 * delta / 1000, 230, 620) };
    if (this.playerTarget && this.moveTo(this.player, this.playerTarget, 132, delta)) { this.playerTarget = null; if (this.playerArrival) { window.dispatchEvent(new CustomEvent('mailroom:desk', { detail: this.playerArrival })); this.playerArrival = null; } }
    if (this.flow === 'courier' && this.moveTo(this.courier, this.courierTarget, 182, delta)) { this.flow = 'handoff'; this.routeMail(); }
    if (this.flow === 'returning' && this.moveTo(this.courier, this.courierTarget, 182, delta)) { this.courier.visible = false; this.flow = null; }
    if (this.mail) { this.mail.progress += delta / 1200; const p = Math.min(1, this.mail.progress), destination = positions.applications; this.mail.x = 660 + (destination[0] - 660) * p; this.mail.y = 383 + (destination[1] - 383) * p; this.mail.setDepth(this.mail.y); if (p >= 1) { this.mail.destroy(); this.mail = null; window.dispatchEvent(new CustomEvent('mailroom:routed', { detail: 'applications' })); this.time.delayedCall(2600, () => this.startDelivery()); } }
  }
}

export function createMailroomGame() { return new Phaser.Game({ type: Phaser.AUTO, parent: 'gameLayer', width: WIDTH, height: HEIGHT, backgroundColor: '#b99f89', scene: Mailroom, scale: { mode: Phaser.Scale.FIT, autoCenter: Phaser.Scale.CENTER_BOTH } }); }
