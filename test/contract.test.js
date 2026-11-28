'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const crypto = require('node:crypto');
const Trading = require('../chaincode/trading');

const trading = new Trading();
const listed = Buffer.from(JSON.stringify({ id: 'A', owner: 'Org1MSP', status: 'LISTED' }));
const code = 'a'.repeat(32);

function context(org, price, tradeCode) {
    return {
        clientIdentity: { getMSPID: () => org },
        stub: {
            getMspID: () => org,
            getState: async () => listed,
            getTransient: () => new Map([['terms', Buffer.from(JSON.stringify({ code: tradeCode, price }))]]),
            putPrivateData: async () => {}
        }
    };
}

test('reject malformed private prices and codes', async () => {
    for (const price of [0, -1, 0.5, '10', Number.MAX_SAFE_INTEGER + 1]) {
        await assert.rejects(trading.RecordTerms(context('Org1MSP', price, code), 'A'), /whole-number/);
    }
    await assert.rejects(trading.RecordTerms(context('Org2MSP', 10, 'short'), 'A'), /trade code/);
});

test('private terms are restricted to the signing organization’s peer', async () => {
    const ctx = context('Org2MSP', 100, code);
    ctx.stub.getMspID = () => 'Org1MSP';
    await assert.rejects(trading.RecordTerms(ctx, 'A'), /own organization/);
    await assert.rejects(trading.ReadMyTerms(ctx, 'A'), /own organization/);
});

test('a different trade code prevents settlement even at the same price', async () => {
    const ctx = context('Org1MSP', 100, code);
    ctx.stub.getPrivateDataHash = async collection => crypto.createHash('sha256')
        .update(JSON.stringify({ id: 'A', price: 100, code: collection.endsWith('Org1MSP') ? code : 'b'.repeat(32) })).digest();
    await assert.rejects(trading.SettleTrade(ctx, 'A'), /differs/);
});

test('Org3 reads shared ownership but cannot list, bid, read private terms or settle', async () => {
    const auditor = context('Org3MSP', 100, code);
    assert.equal(JSON.parse(await trading.ReadAsset(auditor, 'A')).owner, 'Org1MSP');
    await assert.rejects(trading.CreateAsset(auditor, 'A', 'Loom'), /Only Org1/);
    await assert.rejects(trading.RecordTerms(auditor, 'A'), /Unknown trading organization/);
    await assert.rejects(trading.ReadMyTerms(auditor, 'A'), /Unknown trading organization/);
    await assert.rejects(trading.SettleTrade(auditor, 'A'), /Only the current owner/);
});
