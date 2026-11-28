'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const { randomBytes } = require('node:crypto');
const { setTimeout: delay } = require('node:timers/promises');

const seller = 'http://127.0.0.1:3101/api/';
const buyer = 'http://127.0.0.1:3102/api/';

async function request(desk, route, data, expected = 200) {
    const response = await fetch(desk + route, data === undefined ? {} : {
        method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(data)
    });
    const result = await response.json();
    assert.equal(response.status, expected, JSON.stringify(result));
    return result;
}

async function waitForOwner(desk, route, owner) {
    for (let attempt = 0; attempt < 20; attempt++) {
        const records = await request(desk, 'assets');
        const asset = records.find(record => 'assets/' + record.id === route);
        if (asset?.owner === owner) return asset;
        await delay(250);
    }
    assert.fail('Peer did not report owner ' + owner);
}

// Uses real local peers. Each run creates one new asset, preserving other coursework.
test('private prices, ownership checks and matching two-org settlement', { timeout: 150000 }, async () => {
    const id = 'LAB-' + randomBytes(6).toString('hex').toUpperCase();
    const item = 'assets/' + id;
    const code = randomBytes(16).toString('hex');
    assert.equal((await request(buyer, 'session')).org, 'Org2MSP');
    assert.match((await request(buyer, 'assets', { id, description: 'Loom' }, 409)).error, /Only Org1/);
    await request(seller, 'assets', { id, description: 'Loom' }, 201);
    await waitForOwner(buyer, item, 'Org1MSP');
    assert.match((await request(seller, 'assets', { id, description: 'Duplicate' }, 409)).error, /already exists/);
    await request(seller, item + '/terms', { price: 110, code });
    assert.equal(await request(buyer, item + '/terms'), null);
    assert.match((await request(seller, item + '/settle', {}, 409)).error, /Both organizations/);
    await request(buyer, item + '/terms', { price: 100, code });
    assert.equal((await request(seller, item + '/terms')).price, 110);
    assert.equal((await request(buyer, item + '/terms')).price, 100);
    assert.match((await request(seller, item + '/settle', {}, 409)).error, /differs/);
    assert.equal((await request(seller, item)).owner, 'Org1MSP');
    assert.match((await request(buyer, item + '/settle', {}, 409)).error, /Only the current owner/);
    await request(seller, item + '/terms', { price: 100, code });
    await request(seller, item + '/settle', {});
    const record = await waitForOwner(buyer, item, 'Org2MSP');
    assert.equal(record.status, 'SETTLED');
    assert.match(record.transactionId, /^[0-9a-f]{64}$/);
    assert.deepEqual(await request(seller, item), record);
    assert.deepEqual(Object.keys(record).sort(), ['description', 'id', 'owner', 'status', 'transactionId']);
    assert.match((await request(seller, item + '/settle', {}, 409)).error, /already settled/);
    assert.match((await request(buyer, item + '/terms', { price: 50, code }, 409)).error, /already settled/);
    console.log('Committed asset', record.id, '· transaction', record.transactionId);
});
