const axios = require('axios');

exports.dispatch = async (alert) => {
  const promises = [];

  if (alert.channels.includes('slack') && process.env.SLACK_WEBHOOK) {
    promises.push(sendSlack(alert));
  }
  if (alert.channels.includes('discord') && process.env.DISCORD_WEBHOOK) {
    promises.push(sendDiscord(alert));
  }

  // If no webhooks configured, just log
  if (promises.length === 0) {
    console.log(`[ALERT DEMO] Would send ${alert.severity} alert to ${alert.channels.join(',')}: ${alert.message}`);
  } else {
    try {
      await Promise.allSettled(promises);
    } catch (e) {
      console.error('[ALERT DISPATCH ERROR]', e.message);
    }
  }
};

async function sendSlack(alert) {
  const color = alert.severity === 'critical' ? '#FF0000' : alert.severity === 'warning' ? '#FFA500' : '#00FF00';
  await axios.post(process.env.SLACK_WEBHOOK, {
    attachments: [{
      color,
      title: `[${alert.severity.toUpperCase()}] KubeLaunch Alert`,
      text: `*App:* ${alert.appName}\n*Type:* ${alert.type}\n*Message:* ${alert.message}`,
      ts: Math.floor(Date.now() / 1000),
    }],
  });
}

async function sendDiscord(alert) {
  const color = alert.severity === 'critical' ? 16711680 : alert.severity === 'warning' ? 16753920 : 65280;
  await axios.post(process.env.DISCORD_WEBHOOK, {
    embeds: [{
      title: `[${alert.severity.toUpperCase()}] KubeLaunch Alert`,
      description: `**App:** ${alert.appName}\n**Type:** ${alert.type}\n**Message:** ${alert.message}`,
      color,
      timestamp: new Date().toISOString(),
    }],
  });
}
