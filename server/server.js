// Finger Monsters co-op relay. Everyone who connects with the same ?room=name shares a room.
// Text messages are JSON and get passed to the others with the sender's id added.
// Binary messages are voice: [1, radio flag, ...samples]; the others get [1, id low, id high, radio flag, ...samples].
// The first player in a room is its host and runs the kid; if the host leaves, the next player takes over.
import http from 'node:http';
import { WebSocketServer } from 'ws';

const PORT = process.env.PORT || 8080;
const MAX_PER_ROOM = 8;
const rooms = new Map();   // name -> { host, members: Map(id -> socket) }
let nextId = 1;

const server = http.createServer((req, res) => {
  res.writeHead(200, { 'content-type': 'text/plain' });
  res.end(`Finger Monsters server: ${[...rooms.values()].reduce((n, r) => n + r.members.size, 0)} playing in ${rooms.size} rooms\n`);
});
const wss = new WebSocketServer({ server, maxPayload: 64 * 1024 });

function send(ws, obj) { if (ws.readyState === 1) ws.send(JSON.stringify(obj)); }
function others(room, id, fn) { for (const [oid, ws] of room.members) if (oid !== id && ws.readyState === 1) fn(ws); }

wss.on('connection', (ws, req) => {
  const url = new URL(req.url, 'http://x');
  const name = (url.searchParams.get('room') || 'lobby').slice(0, 32).replace(/[^a-z0-9-]/gi, '') || 'lobby';
  if (!rooms.has(name)) rooms.set(name, { host: 0, members: new Map() });
  const room = rooms.get(name);
  if (room.members.size >= MAX_PER_ROOM) { ws.close(4000, 'room full'); return; }
  const id = nextId++ % 60000 || nextId++;
  room.members.set(id, ws);
  if (!room.host) room.host = id;
  ws.isAlive = true;
  ws.on('pong', () => { ws.isAlive = true; });
  send(ws, { t: 'welcome', id, host: room.host });

  ws.on('message', (data, isBinary) => {
    if (isBinary) {
      if (data.length < 3 || data[0] !== 1) return;
      const out = Buffer.allocUnsafe(data.length + 2);
      out[0] = 1; out.writeUInt16LE(id, 1); data.copy(out, 3, 1);
      others(room, id, (o) => o.send(out, { binary: true }));
      return;
    }
    let msg;
    try { msg = JSON.parse(data.toString()); } catch { return; }
    if (typeof msg !== 'object' || !msg || typeof msg.t !== 'string') return;
    if (msg.t === 'kid' && id !== room.host) return;    // only the host runs the kid
    msg.id = id;
    const text = JSON.stringify(msg);
    others(room, id, (o) => o.send(text));
  });

  ws.on('close', () => {
    room.members.delete(id);
    others(room, id, (o) => send(o, { t: 'bye', id }));
    if (room.host === id) {
      room.host = room.members.keys().next().value || 0;
      if (room.host) for (const o of room.members.values()) send(o, { t: 'host', id: room.host });
    }
    if (!room.members.size) rooms.delete(name);
  });
});

// drop connections that stopped answering
setInterval(() => {
  for (const ws of wss.clients) {
    if (!ws.isAlive) { ws.terminate(); continue; }
    ws.isAlive = false;
    ws.ping();
  }
}, 15000);

server.listen(PORT, () => console.log(`Finger Monsters server on port ${PORT}`));
