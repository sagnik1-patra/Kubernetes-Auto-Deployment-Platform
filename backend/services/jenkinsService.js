// =============================================================================
// KubeLaunch – Jenkins Service
// Triggers Jenkins builds via REST API; simulates in demo mode
// =============================================================================
const axios = require('axios');

const JENKINS_URL   = process.env.JENKINS_URL   || 'http://localhost:8080';
const JENKINS_USER  = process.env.JENKINS_USER  || 'admin';
const JENKINS_TOKEN = process.env.JENKINS_TOKEN || '';

async function isJenkinsReachable() {
  try {
    await axios.get(`${JENKINS_URL}/api/json`, {
      auth: { username: JENKINS_USER, password: JENKINS_TOKEN },
      timeout: 4000,
    });
    return true;
  } catch { return false; }
}

// ─── Trigger Build ────────────────────────────────────────────────────────────
exports.triggerBuild = async (appName, branch = 'main', imageTag = '') => {
  const jobName = `kubelaunch-${appName}`;

  if (!JENKINS_TOKEN || !await isJenkinsReachable()) {
    console.log(`[JENKINS DEMO] Would trigger job: ${jobName} branch=${branch}`);
    await simulateBuild(appName);
    return { demo: true, jobName, branch };
  }

  try {
    const params = new URLSearchParams({ BRANCH: branch, IMAGE_TAG: imageTag, APP_NAME: appName });
    const response = await axios.post(
      `${JENKINS_URL}/job/${jobName}/buildWithParameters?${params}`,
      {},
      { auth: { username: JENKINS_USER, password: JENKINS_TOKEN }, timeout: 10000 }
    );
    return { triggered: true, status: response.status, jobName };
  } catch (err) {
    if (err.response?.status === 404) {
      console.warn(`[JENKINS] Job '${jobName}' not found – running demo build`);
      await simulateBuild(appName);
      return { demo: true, reason: 'job-not-found' };
    }
    throw new Error(`Jenkins trigger failed: ${err.message}`);
  }
};

// ─── Get Build Status ─────────────────────────────────────────────────────────
exports.getBuildStatus = async (appName, buildNumber = 'lastBuild') => {
  const jobName = `kubelaunch-${appName}`;
  if (!JENKINS_TOKEN || !await isJenkinsReachable()) {
    return { demo: true, result: 'SUCCESS', duration: 45000, building: false };
  }
  try {
    const { data } = await axios.get(
      `${JENKINS_URL}/job/${jobName}/${buildNumber}/api/json`,
      { auth: { username: JENKINS_USER, password: JENKINS_TOKEN } }
    );
    return { result: data.result, duration: data.duration, building: data.building, url: data.url };
  } catch (err) {
    return { error: err.message };
  }
};

// ─── Demo Build Simulation ────────────────────────────────────────────────────
async function simulateBuild(appName) {
  const stages = ['Checkout', 'Install', 'Test', 'Docker Build', 'Docker Push', 'Deploy Trigger'];
  for (const stage of stages) {
    console.log(`  [JENKINS DEMO] Stage: ${stage} ✔`);
    await new Promise(r => setTimeout(r, 300));
  }
  console.log(`  [JENKINS DEMO] Build completed for: ${appName}`);
}

// ─── Create Job (Jenkinsfile API) ─────────────────────────────────────────────
exports.createJob = async (appName, repoUrl, branch = 'main') => {
  if (!JENKINS_TOKEN || !await isJenkinsReachable()) {
    return { demo: true, message: 'Job creation simulated' };
  }
  const jobXml = generateJobXml(appName, repoUrl, branch);
  try {
    await axios.post(
      `${JENKINS_URL}/createItem?name=kubelaunch-${appName}`,
      jobXml,
      {
        auth: { username: JENKINS_USER, password: JENKINS_TOKEN },
        headers: { 'Content-Type': 'application/xml' },
      }
    );
    return { created: true, jobName: `kubelaunch-${appName}` };
  } catch (err) {
    if (err.response?.status === 400) return { exists: true };
    throw err;
  }
};

function generateJobXml(appName, repoUrl, branch) {
  return `<?xml version='1.1' encoding='UTF-8'?>
<flow-definition plugin="workflow-job">
  <description>KubeLaunch job for ${appName}</description>
  <keepDependencies>false</keepDependencies>
  <definition class="org.jenkinsci.plugins.workflow.cps.CpsScmFlowDefinition">
    <scm class="hudson.plugins.git.GitSCM">
      <userRemoteConfigs>
        <hudson.plugins.git.UserRemoteConfig>
          <url>${repoUrl}</url>
        </hudson.plugins.git.UserRemoteConfig>
      </userRemoteConfigs>
      <branches>
        <hudson.plugins.git.BranchSpec><name>*/${branch}</name></hudson.plugins.git.BranchSpec>
      </branches>
    </scm>
    <scriptPath>jenkins/Jenkinsfile</scriptPath>
    <lightweight>true</lightweight>
  </definition>
</flow-definition>`;
}
