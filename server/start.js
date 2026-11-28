'use strict';

const { once } = require('node:events');
const { openGateway } = require('./gateway');
const { appFor } = require('./routes');

async function main() {
    const sessions = [];
    const servers = [];
    function close() {
        for (const server of servers) server.close();
        for (const session of sessions) session.close();
    }
    try {
        for (const [org, endpoint, port] of [['Org1', '127.0.0.1:7051', 3101], ['Org2', '127.0.0.1:9051', 3102]]) {
            const session = await openGateway(org, endpoint);
            sessions.push(session);
            const msp = org + 'MSP';
            await session.contract.evaluate('ListAssets', { endorsingOrganizations: [msp] });
            const server = appFor(msp, session, port).listen(port, '127.0.0.1');
            servers.push(server);
            await once(server, 'listening');
            console.log(org + ' desk  http://127.0.0.1:' + port);
        }
    } catch (error) {
        close();
        throw error;
    }
    process.once('SIGINT', close);
    process.once('SIGTERM', close);
}

main().catch(error => {
    console.error('Startup failed. Check network, deployment and identity paths.', error.message);
    process.exitCode = 1;
});
