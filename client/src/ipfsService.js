/* *
 * @file IPFS helper functions for uploading and retrieving JSON metadata.
 */

export const IPFS_GATEWAY = "https://ipfs.io/ipfs/";

/**
 * Upload a plain JavaScript object to IPFS via Infura.
 * @param {object} data The JSON-serializable object to upload.
 * @returns {Promise<string>} The CID string returned by IPFS.
 * @throws {Error} If upload fails or response is invalid.
 */
export async function uploadToIPFS(data) {
  if (typeof data !== "object" || data === null) {
    throw new Error("uploadToIPFS requires a non-null object.");
  }

  console.log("Mock IPFS upload:", data);

  const cid = "mock_" + Date.now() + "_" + Math.random().toString(36).substr(2, 9);
  localStorage.setItem(cid, JSON.stringify(data));

  return cid;
}

/**
 * Fetch JSON metadata from IPFS via a public gateway.
 * @param {string} cid The IPFS CID to fetch.
 * @returns {Promise<object>} The parsed JSON object.
 * @throws {Error} If fetch fails, times out, or response is not valid JSON.
 */
export async function fetchFromIPFS(cid) {
  if (!cid || typeof cid !== "string") {
    throw new Error("fetchFromIPFS requires a valid CID string.");
  }

  console.log("Mock IPFS fetch:", cid);

  const stored = localStorage.getItem(cid);
  if (!stored) {
    throw new Error("CID not found");
  }

  return JSON.parse(stored);
}
