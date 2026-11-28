'use strict';

const { openGateway } = require('./gateway');
const { appFor } = require('./routes');

async function start() {
    const session = await openGateway('Org3', '127.0.0.1:11051');
    try {
        await session.contract.evaluate('ListAssets', { endorsingOrganizations: ['Org3MSP'] });
        const server = appFor('Org3MSP', session, 3103).listen(3103, '127.0.0.1');
        server.on('listening', () => console.log('Org3 auditor  http://127.0.0.1:3103'));
        server.on('error', error => { session.close(); console.error(error.message); process.exitCode = 1; });
        for (const signal of ['SIGINT', 'SIGTERM']) process.once(signal, () => server.close(() => session.close()));
    } catch (error) { session.close(); throw error; }
}
start().catch(error => {
    console.error(error.code === 'ENOENT' ? 'Missing Fabric identity files. Complete npm run auditor:join before starting this desk.' : error.message);
    process.exitCode = 1;
});
