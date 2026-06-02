import express from 'express';
import bodyParser from 'body-parser';
import cors from 'cors';
import { spawn } from 'child_process';
import { Server } from '@modelcontextprotocol/sdk/server/index.js';
import { SSEServerTransport } from '@modelcontextprotocol/sdk/server/sse.js';
import { getVersion } from '../lib/getVersion.js';
import { onSignals } from '../lib/onSignals.js';
import { serializeCorsOrigin } from '../lib/serializeCorsOrigin.js';
const setResponseHeaders = ({ res, headers, }) => Object.entries(headers).forEach(([key, value]) => {
    res.setHeader(key, value);
});
export async function stdioToSse(args) {
    const { stdioCmd, port, baseUrl, ssePath, messagePath, logger, corsOrigin, healthEndpoints, headers, } = args;
    logger.info(`  - Headers: ${Object(headers).length ? JSON.stringify(headers) : '(none)'}`);
    logger.info(`  - port: ${port}`);
    logger.info(`  - stdio: ${stdioCmd}`);
    if (baseUrl) {
        logger.info(`  - baseUrl: ${baseUrl}`);
    }
    logger.info(`  - ssePath: ${ssePath}`);
    logger.info(`  - messagePath: ${messagePath}`);
    logger.info(`  - CORS: ${corsOrigin ? `enabled (${serializeCorsOrigin({ corsOrigin })})` : 'disabled'}`);
    logger.info(`  - Health endpoints: ${healthEndpoints.length ? healthEndpoints.join(', ') : '(none)'}`);
    onSignals({ logger });
    const sessions = {};
    const app = express();
    if (corsOrigin) {
        app.use(cors({ origin: corsOrigin }));
    }
    app.use((req, res, next) => {
        if (req.path === messagePath)
            return next();
        return bodyParser.json()(req, res, next);
    });
    for (const ep of healthEndpoints) {
        app.get(ep, (_req, res) => {
            setResponseHeaders({
                res,
                headers,
            });
            res.send('ok');
        });
    }
    app.get(ssePath, async (req, res) => {
        logger.info(`New SSE connection from ${req.ip}`);
        setResponseHeaders({
            res,
            headers,
        });
        const child = spawn(stdioCmd, { shell: true });
        const server = new Server({ name: 'supergateway', version: getVersion() }, { capabilities: {} });
        const sseTransport = new SSEServerTransport(`${baseUrl}${messagePath}`, res);
        let sessionId = sseTransport.sessionId;
        let closed = false;
        const cleanup = () => {
            if (closed)
                return;
            closed = true;
            logger.info(`Cleaning up SSE session ${sessionId}`);
            delete sessions[sessionId];
            try {
                void sseTransport.close().catch((err) => {
                    logger.error(`Failed to close SSE transport (session ${sessionId}):`, err);
                });
            }
            catch (err) {
                logger.error(`Failed to close SSE transport (session ${sessionId}):`, err);
            }
            try {
                void server.close().catch((err) => {
                    logger.error(`Failed to close MCP server protocol (session ${sessionId}):`, err);
                });
            }
            catch (err) {
                logger.error(`Failed to close MCP server protocol (session ${sessionId}):`, err);
            }
            if (!child.killed) {
                child.kill();
            }
            setTimeout(() => {
                logger.info(`Restarting gateway process after SSE session ${sessionId} closed`);
                process.exit(0);
            }, 250);
        };
        child.on('exit', (code, signal) => {
            logger.error(`Child exited (session ${sessionId}): code=${code}, signal=${signal}`);
            cleanup();
        });
        try {
            await server.connect(sseTransport);
        }
        catch (err) {
            logger.error(`Failed to connect MCP server protocol (session ${sessionId}):`, err);
            cleanup();
            return;
        }
        sessionId = sseTransport.sessionId;
        if (sessionId) {
            sessions[sessionId] = { transport: sseTransport, response: res, server, child };
        }
        sseTransport.onmessage = (msg) => {
            logger.info(`SSE → Child (session ${sessionId}): ${JSON.stringify(msg)}`);
            child.stdin.write(JSON.stringify(msg) + '\n');
        };
        sseTransport.onclose = () => {
            logger.info(`SSE connection closed (session ${sessionId})`);
            cleanup();
        };
        sseTransport.onerror = (err) => {
            logger.error(`SSE error (session ${sessionId}):`, err);
            cleanup();
        };
        req.on('close', () => {
            logger.info(`Client disconnected (session ${sessionId})`);
        });
        let buffer = '';
        child.stdout.on('data', (chunk) => {
            buffer += chunk.toString('utf8');
            const lines = buffer.split(/\r?\n/);
            buffer = lines.pop() ?? '';
            lines.forEach((line) => {
                if (!line.trim())
                    return;
                try {
                    const jsonMsg = JSON.parse(line);
                    logger.info('Child → SSE:', jsonMsg);
                    try {
                        sseTransport.send(jsonMsg);
                    }
                    catch (err) {
                        logger.error(`Failed to send to session ${sessionId}:`, err);
                        cleanup();
                    }
                }
                catch {
                    logger.error(`Child non-JSON: ${line}`);
                }
            });
        });
        child.stderr.on('data', (chunk) => {
            logger.error(`Child stderr (session ${sessionId}): ${chunk.toString('utf8')}`);
        });
    });
    // @ts-ignore
    app.post(messagePath, async (req, res) => {
        const sessionId = req.query.sessionId;
        setResponseHeaders({
            res,
            headers,
        });
        if (!sessionId) {
            return res.status(400).send('Missing sessionId parameter');
        }
        const session = sessions[sessionId];
        if (session?.transport?.handlePostMessage) {
            logger.info(`POST to SSE transport (session ${sessionId})`);
            await session.transport.handlePostMessage(req, res);
        }
        else {
            res.status(503).send(`No active SSE connection for session ${sessionId}`);
        }
    });
    app.listen(port, () => {
        logger.info(`Listening on port ${port}`);
        logger.info(`SSE endpoint: http://localhost:${port}${ssePath}`);
        logger.info(`POST messages: http://localhost:${port}${messagePath}`);
    });
}
