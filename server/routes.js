'use strict';

const express = require('express');
const path = require('node:path');
const { CommitError } = require('@hyperledger/fabric-gateway');
const decoder = new TextDecoder();

function appFor(org, { contract, channel, peer }, port) {
    const app = express();
    // Each local port has a fixed identity. Never accept an MSP choice from a form.
    app.use((req, res, next) => {
        if (req.headers.host !== '127.0.0.1:' + port) {
            const message = 'Open this desk at http://127.0.0.1:' + port + ' (use 127.0.0.1, not localhost).';
            return req.path.startsWith('/api/') ? res.status(403).json({ error: message }) : res.status(403).type('text/plain').send(message);
        }
        const origin = req.get('origin');
        if (origin && origin !== 'http://127.0.0.1:' + port) return res.sendStatus(403);
        res.set('Cache-Control', 'no-store');
        if (req.method === 'POST' && !req.is('application/json')) return res.sendStatus(415);
        next();
    });
    app.use(express.json({ limit: '4kb' }));
    app.use(express.static(path.join(__dirname, '../public')));
    app.get('/api/session', (req, res) => res.json({ org, channel, peer }));

    async function read(name, args) {
        return JSON.parse(decoder.decode(await contract.evaluate(name, {
            arguments: args, endorsingOrganizations: [org]
        })));
    }
    app.get('/api/assets', async (req, res) => res.json(await read('ListAssets', [])));
    app.get('/api/assets/:id', async (req, res) => res.json(await read('ReadAsset', [req.params.id])));
    app.get('/api/assets/:id/terms', async (req, res) => res.json(await read('ReadMyTerms', [req.params.id])));
    app.post('/api/assets', async (req, res) => {
        const { id, description } = req.body || {};
        if (typeof id !== 'string' || typeof description !== 'string') {
            return res.status(400).json({ error: 'Enter an asset ID and description.' });
        }
        await contract.submit('CreateAsset', { arguments: [id, description], endorsingOrganizations: [org] });
        res.status(201).json({ message: 'Asset listed.' });
    });
    app.post('/api/assets/:id/terms', async (req, res) => {
        const { price, code } = req.body || {};
        await contract.submit('RecordTerms', {
            arguments: [req.params.id],
            transientData: { terms: JSON.stringify({ price, code }) },
            endorsingOrganizations: [org]
        });
        res.json({ message: 'Your organization’s terms were committed.' });
    });
    app.post('/api/assets/:id/settle', async (req, res) => {
        await contract.submit('SettleTrade', {
            arguments: [req.params.id], endorsingOrganizations: ['Org1MSP', 'Org2MSP']
        });
        res.json({ message: 'Ownership transferred to Org2.' });
    });
    app.use((err, req, res, next) => {
        const details = [err.message];
        if (Array.isArray(err.details)) details.push(...err.details.map(detail => detail.message));
        const rejection = details.map(detail => detail?.match(/Trade: ([^\n]+)/)?.[1]).find(Boolean);
        if (rejection) return res.status(409).json({ error: rejection });
        if (err instanceof CommitError) return res.status(409).json({ error: 'Commit rejected. Refresh before retrying.' });
        if (err.status === 400 || err.status === 413) return res.status(err.status).json({ error: 'Invalid request body.' });
        console.error('Fabric request failed:', err.name, err.code);
        res.status(503).json({ error: 'Could not confirm the Fabric result. Check the network and refresh before retrying.' });
    });
    return app;
}

module.exports = { appFor };
