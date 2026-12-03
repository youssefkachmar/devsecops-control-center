const http = require("http");
const lodash = require("lodash");

http.createServer((req, res) => {
    res.writeHead(200, {
        "Content-Type": "text/html; charset=utf-8"
    });

    res.end(`
        <body style="font-family:Arial;text-align:center;padding:80px">
            <h1>DSOC | Service Status</h1>
            <h2 style="color:green">Application operationnelle</h2>
            <p>Runtime : Node.js</p>
            <p>Version Lodash : ${lodash.VERSION}</p>
            <p>Deployee automatiquement sur Microsoft Azure</p>
        </body>
    `);
}).listen(80, "0.0.0.0");