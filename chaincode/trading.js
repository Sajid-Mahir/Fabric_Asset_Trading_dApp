'use strict';

const { Contract } = require('fabric-contract-api');
const { KeyEndorsementPolicy } = require('fabric-shim');

const SELLER = 'Org1MSP';
const BUYER = 'Org2MSP';

function requireTrade(condition, message) {
    if (!condition) throw new Error('Trade: ' + message);
}

function assetKey(id) {
    requireTrade(/^[A-Z0-9][A-Z0-9-]{0,31}$/.test(id), 'Use an asset ID of 1–32 uppercase letters, digits or hyphens.');
    return 'asset:' + id;
}

async function readAsset(ctx, id) {
    const bytes = await ctx.stub.getState(assetKey(id));
    requireTrade(bytes.length, 'Asset does not exist.');
    return JSON.parse(bytes.toString());
}

function privateCollection(ctx) {
    const org = ctx.clientIdentity.getMSPID();
    requireTrade(org === SELLER || org === BUYER, 'Unknown trading organization.');
    requireTrade(org === ctx.stub.getMspID(), 'Use a peer in your own organization for private terms.');
    return '_implicit_org_' + org;
}

class AssetTrading extends Contract {
    async CreateAsset(ctx, id, description) {
        requireTrade(ctx.clientIdentity.getMSPID() === SELLER, 'Only Org1 can list assets.');
        const key = assetKey(id);
        requireTrade(description.trim().length > 0 && description.length <= 100, 'Enter a description of 1–100 characters.');
        requireTrade(!(await ctx.stub.getState(key)).length, 'Asset ID already exists.');
        const asset = { id, description: description.trim(), owner: SELLER, status: 'LISTED' };
        await ctx.stub.putState(key, Buffer.from(JSON.stringify(asset)));

        // Future updates to this public asset require a peer from each organization.
        const policy = new KeyEndorsementPolicy();
        policy.addOrgs('PEER', SELLER, BUYER);
        await ctx.stub.setStateValidationParameter(key, policy.getPolicy());
    }

    async ListAssets(ctx) {
        const assets = [];
        for await (const entry of ctx.stub.getStateByRange('asset:', 'asset;')) {
            assets.push(JSON.parse(entry.value.toString()));
        }
        return JSON.stringify(assets);
    }

    async ReadAsset(ctx, id) {
        return JSON.stringify(await readAsset(ctx, id));
    }

    async RecordTerms(ctx, id) {
        const collection = privateCollection(ctx);
        const asset = await readAsset(ctx, id);
        requireTrade(asset.status === 'LISTED', 'This trade has already settled.');

        // Both parties use the same random trade code, exchanged outside Fabric.
        // The transient field never appears as a public transaction argument.
        const input = ctx.stub.getTransient().get('terms');
        requireTrade(input && input.length <= 256, 'Private terms are required.');
        const { price, code } = JSON.parse(input.toString());
        requireTrade(Number.isSafeInteger(price) && price > 0, 'Enter a positive whole-number price.');
        requireTrade(typeof code === 'string' && /^[a-f0-9]{32}$/.test(code), 'Enter the 32-character trade code.');
        const terms = Buffer.from(JSON.stringify({ id, price, code }));
        await ctx.stub.putPrivateData(collection, id, terms);
    }

    async ReadMyTerms(ctx, id) {
        await readAsset(ctx, id);
        const terms = await ctx.stub.getPrivateData(privateCollection(ctx), id);
        return terms.length ? terms.toString() : 'null';
    }

    async SettleTrade(ctx, id) {
        const asset = await readAsset(ctx, id);
        requireTrade(asset.status === 'LISTED', 'This trade has already settled.');
        requireTrade(ctx.clientIdentity.getMSPID() === asset.owner, 'Only the current owner can settle.');
        // Both peers can verify hashes without reading the other peer's private data.
        const ask = await ctx.stub.getPrivateDataHash('_implicit_org_' + SELLER, id);
        const bid = await ctx.stub.getPrivateDataHash('_implicit_org_' + BUYER, id);
        requireTrade(ask && ask.length && bid && bid.length, 'Both organizations must record terms.');
        requireTrade(Buffer.from(ask).equals(Buffer.from(bid)), 'Price or trade code differs. Ownership is unchanged.');
        asset.owner = BUYER;
        asset.status = 'SETTLED';
        asset.transactionId = ctx.stub.getTxID();
        await ctx.stub.putState(assetKey(id), Buffer.from(JSON.stringify(asset)));
    }
}

module.exports = AssetTrading;
