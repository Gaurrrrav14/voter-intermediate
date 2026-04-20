/**
 * Generate a cryptographically secure 32-byte secret.
 * @returns {string} A 32-byte hex string prefixed with 0x.
 */
export function generateSecret() {
  const bytes = new Uint8Array(32);
  window.crypto.getRandomValues(bytes);
  return `0x${Array.from(bytes)
    .map((byte) => byte.toString(16).padStart(2, "0"))
    .join("")}`;
}

/**
 * Build a commitment hash for a candidate vote.
 * @param {object} web3 A web3 instance with utils.soliditySha3 available.
 * @param {number|string|BN} candidateId The candidate id.
 * @param {string} secret A 32-byte hex string secret.
 * @returns {string} The commitment hash as a bytes32 hex string.
 */
export function buildCommitment(web3, candidateId, secret) {
  if (!web3 || !web3.utils || typeof web3.utils.soliditySha3 !== "function") {
    throw new Error("A valid web3 instance is required for buildCommitment.");
  }
  return web3.utils.soliditySha3(
    { type: "uint256", value: candidateId },
    { type: "bytes32", value: secret }
  );
}

/**
 * Save reveal data locally for a voter account.
 * @param {string} account The voter's wallet address.
 * @param {number|string} candidateId The selected candidate id.
 * @param {string} secret The vote secret.
 */
export function saveRevealData(account, candidateId, secret) {
  if (!account) {
    throw new Error("Account is required to save reveal data.");
  }
  console.warn("localStorage is not secure for production use.");
  const payload = {
    candidateId,
    secret,
    timestamp: Date.now(),
  };
  window.localStorage.setItem(`reveal_${account}`, JSON.stringify(payload));
}

/**
 * Load stored reveal data for a voter account.
 * @param {string} account The voter's wallet address.
 * @returns {{candidateId: number|string, secret: string}|null} The stored reveal data or null.
 */
export function loadRevealData(account) {
  if (!account) {
    return null;
  }
  const raw = window.localStorage.getItem(`reveal_${account}`);
  if (!raw) {
    return null;
  }
  try {
    const parsed = JSON.parse(raw);
    if (
      parsed &&
      (parsed.candidateId !== undefined || parsed.candidateId === 0) &&
      typeof parsed.secret === "string"
    ) {
      return {
        candidateId: parsed.candidateId,
        secret: parsed.secret,
      };
    }
  } catch (error) {
    console.warn("Failed to parse reveal data from localStorage.", error);
  }
  return null;
}
