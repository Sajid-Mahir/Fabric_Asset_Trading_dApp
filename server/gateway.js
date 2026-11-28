'use strict';

const fs = require('node:fs/promises');
const path = require('node:path');
const crypto = require('node:crypto');
const grpc = require('@grpc/grpc-js');
const { connect, signers } = require('@hyperledger/fabric-gateway');

const runtime = process.env.TRADING_RUNTIME || path.resolve(__dirname, '../.runtime');
const network = process.env.FABRIC_NETWORK_DIR || path.join(runtime, 'test-network');

async function onlyFile(directory) {
    const files = (await fs.readdir(directory, { withFileTypes: true })).filter(entry => entry.isFile());
    if (files.length !== 1) throw new Error('Expected one Fabric identity file in ' + directory);
    return fs.readFile(path.join(directory, files[0].name));
}

async function openGateway(org, endpoint) {
    const domain = org.toLowerCase() + '.example.com';
    const home = path.join(network, 'organizations/peerOrganizations', domain);
    const msp = path.join(home, 'users', 'User1@' + domain, 'msp');
    const peer = 'peer0.' + domain;
    const certificate = await onlyFile(path.join(msp, 'signcerts'));
    const key = crypto.createPrivateKey(await onlyFile(path.join(msp, 'keystore')));
    const tls = await fs.readFile(path.join(home, 'peers', peer, 'tls/ca.crt'));
    const client = new grpc.Client(endpoint, grpc.credentials.createSsl(tls), {
        'grpc.ssl_target_name_override': peer
    });
    const gateway = connect({
        client,
        identity: { mspId: org + 'MSP', credentials: certificate },
        signer: signers.newPrivateKeySigner(key),
        evaluateOptions: () => ({ deadline: Date.now() + 15000 }),
        endorseOptions: () => ({ deadline: Date.now() + 30000 }),
        submitOptions: () => ({ deadline: Date.now() + 15000 }),
        commitStatusOptions: () => ({ deadline: Date.now() + 60000 })
    });
    const channel = gateway.getNetwork(process.env.FABRIC_CHANNEL || 'mychannel');
    const contract = channel.getContract('bractrade');
    return { contract, channel: channel.getName(), peer, close() { gateway.close(); client.close(); } };
}

module.exports = { openGateway };
