import './style.css';
import './game.css';
import { createMailroomGame } from './game.js';

const $ = (selector) => document.querySelector(selector);
const teams = {
  manager: { name: 'Mara', role: 'Manager', status: 'Sorting new mail', detail: 'Reads the room and turns mail into a short, calm plan.', attention: 'One thing needs your call', attentionText: 'Your Revolut payment is due tomorrow.', items: [['Revolut', 'Pay August statement', 'Tomorrow'], ['Airtable', 'Confirm design review', 'Today'], ['Kite Labs', 'Final round invite', 'New']] },
  finance: { name: 'Fin', role: 'Finance', status: '1 payment wants attention', detail: 'Receipts, renewals, statements, and anything money-shaped.', attention: '$1,240 due tomorrow', attentionText: 'Your Revolut statement is waiting for approval.', items: [['Revolut', 'August statement · $1,240', 'Tomorrow'], ['Linear', 'Invoice paid', 'Today'], ['Figma', 'Renewal coming up', 'Sep 03']] },
  calendar: { name: 'Cleo', role: 'Calendar', status: 'Preparing two meetings', detail: 'Keeps meetings, events, and time-sensitive replies in order.', attention: 'Your next meeting is in 32 min', attentionText: 'Design review with Aanya starts at 11:00.', items: [['Aanya Shah', 'Design review · video call', '11:00'], ['Alex Kim', 'Coffee at Arquet', '13:30'], ['Team offsite', 'RSVP requested', 'Sep 06']] },
  tasks: { name: 'Toby', role: 'Tasks', status: 'Collecting four next actions', detail: 'Converts loose email threads into small, clear next actions.', attention: 'Four tasks are still open', attentionText: 'Two can be finished in under five minutes.', items: [['Insurance Co.', 'Upload proof of address', '5 min'], ['Airtable', 'Comment on research doc', '10 min'], ['Mom', 'Send flight details', '2 min']] },
  applications: { name: 'June', role: 'Applications', status: 'Watching a promising thread', detail: 'Tracks interviews, applications, and every important reply.', attention: 'A reply is waiting on you', attentionText: 'Kite Labs asked for availability today.', items: [['Kite Labs', 'Final-round invitation', 'Reply today'], ['Vercel', 'Application received', 'Yesterday'], ['Notion', 'Under review', 'Aug 26']] }
};
let toastTimer;

function toast(title, copy, badge = '1') {
  $('#toastTitle').textContent = title;
  $('#toastCopy').textContent = copy;
  $('#toastBadge').textContent = badge;
  $('#mailToast').classList.add('is-visible');
  clearTimeout(toastTimer);
  toastTimer = setTimeout(() => $('#mailToast').classList.remove('is-visible'), 4600);
}

function openDesk(id) {
  const team = teams[id];
  if (!team) return;
  $('#sheetEyebrow').textContent = `${team.role.toUpperCase()} DESK`;
  $('#sheetTitle').textContent = `${team.name} is on it.`;
  $('#sheetSubtitle').textContent = team.detail;
  $('#priorityTitle').textContent = team.attention;
  $('#priorityText').textContent = team.attentionText;
  $('#sheetList').innerHTML = team.items.map(([from, subject, when]) => `<button class="message"><span>${from[0]}</span><div><b>${from}</b><small>${subject}</small></div><time>${when}</time></button>`).join('');
  $('#detailSheet').classList.add('is-open');
}

function renderRoster() {
  $('#agentList').innerHTML = Object.entries(teams).map(([id, team], index) => `<button class="agent-row" data-team="${id}"><span class="agent-dot ${index === 0 ? 'working' : ''}"></span><div><b>${team.name}</b><small>${team.status}</small></div><i>›</i></button>`).join('');
  document.querySelectorAll('.agent-row').forEach((row) => row.addEventListener('click', () => window.dispatchEvent(new CustomEvent('mailroom:walkTo', { detail: row.dataset.team }))));
}

renderRoster();
$('#closeSheet').addEventListener('click', () => $('#detailSheet').classList.remove('is-open'));
$('#openFocus').addEventListener('click', () => toast('Focus list ready', 'Mara collected 4 next actions.', '4'));
$('#archiveButton').addEventListener('click', () => toast('Nothing archived', 'Every desk is still in the room.', '0'));
$('#receiveButton').addEventListener('click', () => window.dispatchEvent(new Event('mailroom:route')));
window.addEventListener('mailroom:move', () => $('#playHint').classList.add('is-hidden'));
window.addEventListener('mailroom:desk', (event) => openDesk(event.detail));
window.addEventListener('mailroom:status', (event) => {
  const { title, copy, badge } = event.detail;
  $('#activeCount').textContent = '2 ACTIVE';
  $('#activityCount').textContent = '2 / 12';
  toast(title, copy, badge);
});
window.addEventListener('mailroom:routed', (event) => {
  $('#routedCount').textContent = '15';
  $('#inboxCount').textContent = '9';
  toast('Mara routed a message', 'June is now holding a Kite Labs reply.', '9');
  setTimeout(() => openDesk(event.detail), 300);
});

createMailroomGame();
