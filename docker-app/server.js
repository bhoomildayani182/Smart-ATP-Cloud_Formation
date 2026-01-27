const express = require('express');
const app = express();
const PORT = 80;

// Health check endpoint
app.get('/HealthCheck', (req, res) => {
    res.status(200).json({
        status: 'healthy',
        timestamp: new Date().toISOString(),
        service: 'smart-atp-api'
    });
});

// Root endpoint
app.get('/', (req, res) => {
    res.status(200).json({
        message: 'Smart ATP API is running',
        version: '1.0.0',
        endpoints: {
            health: '/HealthCheck',
            root: '/'
        }
    });
});

// API endpoint example
app.get('/api/status', (req, res) => {
    res.status(200).json({
        status: 'operational',
        uptime: process.uptime(),
        memory: process.memoryUsage()
    });
});

app.listen(PORT, '0.0.0.0', () => {
    console.log(`Server running on port ${PORT}`);
    console.log(`Health check available at: http://localhost:${PORT}/HealthCheck`);
});
