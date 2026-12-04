// lib/utils/whatsappTemplates.js
//
// Central place for every customer-facing WhatsApp message in the ticket
// lifecycle. Keep the TEXT versions here for local dev / plain-text sending.
// For production, create matching APPROVED TEMPLATES in Meta Business
// Manager with the SAME variable order, then use sendWhatsAppTemplate()
// with these same param arrays instead.

const APP_STORE_URL = 'https://apps.apple.com/in/app/zhini/id6822652698';
const PLAY_STORE_URL = 'https://play.google.com/store/apps/details?id=com.zhini.mobile&hl=en_IN';

// Appended to every message so the customer can always install the app.
function appLinksFooter() {
  return (
    `\n\n📱 *Get the Zhini app*\n` +
    `Android: ${PLAY_STORE_URL}\n` +
    `iPhone: ${APP_STORE_URL}`
  );
}

function ticketAcceptedMessage({ customerName, ticketId, providerName, appliance, address, availableTime }) {
  return (
    `Hi ${customerName}, your service request has been *accepted*. ✅\n\n` +
    `*Ticket ID:* ${ticketId}\n` +
    `*Appliance/Issue:* ${appliance}\n` +
    `*Address:* ${address}\n` +
    `*Preferred time:* ${availableTime}\n` +
    `*Technician:* ${providerName}\n\n` +
    `We'll notify you here as the status updates.` +
    appLinksFooter()
  );
}

function technicianReachedMessage({ customerName, ticketId, providerName }) {
  return (
    `Hi ${customerName}, your technician *${providerName}* has *reached* your location ` +
    `for Ticket ${ticketId}. 🚗` +
    appLinksFooter()
  );
}

function waitingForPartsMessage({ customerName, ticketId }) {
  return (
    `Hi ${customerName}, your service (Ticket ${ticketId}) is currently *waiting for spare parts*. ⏳ ` +
    `We'll update you once the part arrives and work resumes.` +
    appLinksFooter()
  );
}

function serviceCompletedMessage({ customerName, ticketId, providerName }) {
  return (
    `Hi ${customerName}, your service (Ticket ${ticketId}) has been marked *completed* by ${providerName}. ✅\n\n` +
    `Thank you for using our service!` +
    appLinksFooter()
  );
}

// Promo message already is about the app, so the links are part of the body
// (no extra footer, to avoid showing them twice).
function appPromoMessage({ customerName }) {
  return (
    `Hi ${customerName}, if you'd like to track future service requests, view warranty info, ` +
    `and book service faster next time — install our app:\n\n` +
    `Android: ${PLAY_STORE_URL}\n` +
    `iPhone: ${APP_STORE_URL}`
  );
}

module.exports = {
  APP_STORE_URL,
  PLAY_STORE_URL,
  ticketAcceptedMessage,
  technicianReachedMessage,
  waitingForPartsMessage,
  serviceCompletedMessage,
  appPromoMessage,
};