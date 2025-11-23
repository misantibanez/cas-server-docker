from flask import Flask, session, redirect, url_for, request, render_template_string
import requests
from urllib.parse import urlencode
import os
import uuid
import redis
import json
from datetime import datetime, timedelta
from werkzeug.middleware.proxy_fix import ProxyFix

app = Flask(__name__)
app.secret_key = os.environ.get('SECRET_KEY', 'dev-secret-key-change-in-production')

# Configurar Flask para que confíe en el proxy de Azure App Service y use HTTPS
app.wsgi_app = ProxyFix(app.wsgi_app, x_proto=1, x_host=1)

# Configuración del servidor CAS
CAS_SERVER = os.environ.get('CAS_SERVER', 'http://cas-server-aci.eastus.azurecontainer.io:8080/cas')
APP_URL = os.environ.get('APP_URL', 'http://localhost:5000')

# Configuración de Redis
REDIS_CONNECTION_STRING = os.environ.get('REDIS_CONNECTION_STRING')
redis_client = None

# Inicializar conexión a Redis
if REDIS_CONNECTION_STRING:
    try:
        redis_client = redis.from_url(REDIS_CONNECTION_STRING, decode_responses=True)
        redis_client.ping()
        print("✅ Connected to Redis successfully")
    except Exception as e:
        print(f"⚠️ Warning: Could not connect to Redis: {e}")
        redis_client = None
else:
    print("⚠️ Warning: REDIS_CONNECTION_STRING not configured")

# Configuración de Azure API Management
APIM_URL = os.environ.get('APIM_URL', 'https://apim-sigfjriidvekq.azure-api.net')
APIM_SUBSCRIPTION_KEY = os.environ.get('APIM_SUBSCRIPTION_KEY', '')
FAVORITE_PAYMENTS_API = f"{APIM_URL}/api/favorite-payments"

# Template HTML simple
HOME_TEMPLATE = '''
<!DOCTYPE html>
<html>
<head>
    <title>Aplicación CAS Demo</title>
    <style>
        body {
            font-family: Arial, sans-serif;
            max-width: 800px;
            margin: 50px auto;
            padding: 20px;
            background: #f5f5f5;
        }
        .container {
            background: white;
            padding: 30px;
            border-radius: 8px;
            box-shadow: 0 2px 4px rgba(0,0,0,0.1);
        }
        .user-info {
            background: #e8f5e9;
            padding: 15px;
            border-radius: 4px;
            margin: 20px 0;
        }
        .btn {
            display: inline-block;
            padding: 10px 20px;
            margin: 10px 5px;
            background: #2196F3;
            color: white;
            text-decoration: none;
            border-radius: 4px;
            border: none;
            cursor: pointer;
        }
        .btn-danger {
            background: #f44336;
        }
        .welcome {
            color: #1976D2;
        }
        h1 {
            color: #333;
        }
    </style>
</head>
<body>
    <div class="container">
        <h1>🔐 Aplicación Demo con CAS SSO</h1>
        
        {% if username %}
            <div class="user-info">
                <h2 class="welcome">¡Bienvenido, {{ username }}!</h2>
                <p><strong>Autenticado con CAS</strong></p>
                <p>Ticket de sesión: <code>{{ ticket }}</code></p>
                <p>Session ID: <code>{{ session_id }}</code></p>
            </div>
            
            <h3>Información de la sesión:</h3>
            <ul>
                {% for key, value in attributes.items() %}
                    <li><strong>{{ key }}:</strong> {{ value }}</li>
                {% endfor %}
            </ul>
            
            <h3>Probar autenticación:</h3>
            <a href="{{ url_for('payments') }}" class="btn">Ver Pagos (con Bypass)</a>
            <a href="{{ url_for('payments_with_cas_ticket') }}" class="btn" style="background-color: #28a745;">Ver Pagos (con Ticket CAS)</a>
            <a href="{{ url_for('logout') }}" class="btn btn-danger">Cerrar Sesión</a>
        {% else %}
            <p>Esta es una aplicación de demostración que utiliza CAS para autenticación Single Sign-On (SSO).</p>
            <p>Haz clic en el botón para iniciar sesión con tus credenciales de CAS:</p>
            <a href="{{ url_for('login') }}" class="btn">Iniciar Sesión con CAS</a>
            
            <div style="margin-top: 30px; padding: 15px; background: #fff3cd; border-radius: 4px;">
                <h4>Credenciales de prueba:</h4>
                <ul>
                    <li><strong>Usuario:</strong> casuser</li>
                    <li><strong>Contraseña:</strong> Mellon</li>
                </ul>
            </div>
        {% endif %}
        
        <hr style="margin-top: 30px;">
        <p style="color: #666; font-size: 14px;">
            CAS Server: <code>{{ cas_server }}</code><br>
            App URL: <code>{{ app_url }}</code>
        </p>
    </div>
</body>
</html>
'''

@app.route('/')
def home():
    """Página principal"""
    username = session.get('username')
    ticket = session.get('ticket')
    attributes = session.get('attributes', {})
    session_id = session.get('session_id', 'N/A')
    
    return render_template_string(
        HOME_TEMPLATE,
        username=username,
        ticket=ticket,
        session_id=session_id,
        attributes=attributes,
        cas_server=CAS_SERVER,
        app_url=APP_URL
    )

@app.route('/login')
def login():
    """Redirige al servidor CAS para autenticación"""
    service_url = url_for('cas_callback', _external=True)
    cas_login_url = f"{CAS_SERVER}/login?{urlencode({'service': service_url})}"
    return redirect(cas_login_url)

@app.route('/cas-callback')
def cas_callback():
    """Callback después de la autenticación en CAS"""
    ticket = request.args.get('ticket')
    
    if not ticket:
        return "Error: No se recibió ticket de CAS", 400
    
    # Validar el ticket con el servidor CAS usando proxyValidate
    service_url = url_for('cas_callback', _external=True)
    
    # Usar HTTPS para pgtUrl - Container App expone HTTPS públicamente
    pgt_url = url_for('pgt_callback', _external=True, _scheme='https')
    validate_url = f"{CAS_SERVER}/proxyValidate"
    
    print(f"🔐 Validando ticket con proxyValidate")
    print(f"   Service URL: {service_url}")
    print(f"   PGT Callback URL: {pgt_url}")
    
    try:
        response = requests.get(validate_url, params={
            'service': service_url,
            'ticket': ticket,
            'pgtUrl': pgt_url
        })
        
        # Parsear respuesta XML (simplificado)
        if 'authenticationSuccess' in response.text:
            # Extraer username del XML
            import re
            username_match = re.search(r'<cas:user>(.*?)</cas:user>', response.text)
            
            if username_match:
                username = username_match.group(1)
                
                # Generar session ID único
                session_id = str(uuid.uuid4())
                
                # Extraer Proxy Granting Ticket IOU (para proxy authentication)
                pgt_iou_match = re.search(r'<cas:proxyGrantingTicket>(.*?)</cas:proxyGrantingTicket>', response.text)
                pgt_iou = pgt_iou_match.group(1) if pgt_iou_match else None
                
                # Extraer atributos adicionales si existen
                attributes = {}
                attr_matches = re.findall(r'<cas:(\w+)>(.*?)</cas:', response.text)
                for attr_name, attr_value in attr_matches:
                    if attr_name != 'user':
                        attributes[attr_name] = attr_value
                
                # Guardar en sesión Flask
                session['session_id'] = session_id
                session['username'] = username
                session['ticket'] = ticket
                session['authenticated'] = True
                
                # Guardar PGT IOU si existe
                if pgt_iou:
                    session['pgt_iou'] = pgt_iou
                    print(f"✅ PGT IOU received: {pgt_iou[:20]}...")
                else:
                    print("⚠️  No PGT IOU received from CAS")
                session['attributes'] = attributes
                
                # Guardar en Redis si está disponible
                if redis_client:
                    try:
                        session_data = {
                            'session_id': session_id,
                            'username': username,
                            'ticket': ticket,
                            'attributes': attributes,
                            'created_at': datetime.utcnow().isoformat(),
                            'cas_server': CAS_SERVER
                        }
                        
                        # Guardar con expiración de 1 hora
                        redis_client.setex(
                            f"session:{session_id}",
                            timedelta(hours=1),
                            json.dumps(session_data)
                        )
                        print(f"✅ Session saved to Redis: session:{session_id}")
                    except Exception as e:
                        print(f"⚠️ Warning: Could not save to Redis: {e}")
                
                return redirect(url_for('home'))
            else:
                return f"Error: No se pudo extraer el usuario de la respuesta CAS<br><pre>{response.text}</pre>", 400
        else:
            return f"Error: Validación de ticket fallida<br><pre>{response.text}</pre>", 400
            
    except Exception as e:
        return f"Error al validar ticket: {str(e)}", 500

@app.route('/pgtCallback')
def pgt_callback():
    """Callback para recibir el Proxy Granting Ticket (PGT) de CAS"""
    pgt_iou = request.args.get('pgtIou')
    pgt_id = request.args.get('pgtId')
    
    # CAS primero hace una llamada de validación sin parámetros para verificar que el endpoint es alcanzable
    # Debe responder 200 OK para pasar la validación
    if not pgt_iou or not pgt_id:
        return "OK", 200
    
    # Guardar PGT en Redis con el IOU como key
    if redis_client:
        try:
            redis_client.setex(
                f"pgt:{pgt_iou}",
                timedelta(hours=1),
                pgt_id
            )
            print(f"✅ PGT saved to Redis: {pgt_iou[:20]}... -> {pgt_id[:20]}...")
            return "PGT received", 200
        except Exception as e:
            print(f"⚠️ Error saving PGT to Redis: {e}")
            return f"Error: {str(e)}", 500
    else:
        return "Error: Redis not configured", 500

@app.route('/logout')
def logout():
    """Cierra sesión local y redirige al logout de CAS"""
    # Eliminar de Redis si existe
    session_id = session.get('session_id')
    if session_id and redis_client:
        try:
            redis_client.delete(f"session:{session_id}")
            print(f"✅ Session deleted from Redis: session:{session_id}")
        except Exception as e:
            print(f"⚠️ Warning: Could not delete from Redis: {e}")
    
    session.clear()
    cas_logout_url = f"{CAS_SERVER}/logout?{urlencode({'service': url_for('home', _external=True)})}"
    return redirect(cas_logout_url)

def get_proxy_ticket(target_service):
    """Obtiene un Proxy Ticket para el servicio target usando el PGT almacenado"""
    pgt_iou = session.get('pgt_iou')
    if not pgt_iou:
        return None, "No PGT IOU in session"
    
    # Recuperar PGT de Redis
    if not redis_client:
        return None, "Redis not configured"
    
    try:
        pgt = redis_client.get(f"pgt:{pgt_iou}")
        if not pgt:
            return None, "PGT not found in Redis"
        
        # Solicitar Proxy Ticket a CAS
        proxy_url = f"{CAS_SERVER}/proxy"
        response = requests.get(proxy_url, params={
            'pgt': pgt,
            'targetService': target_service
        })
        
        if 'proxySuccess' in response.text:
            import re
            pt_match = re.search(r'<cas:proxyTicket>(.*?)</cas:proxyTicket>', response.text)
            if pt_match:
                proxy_ticket = pt_match.group(1)
                print(f"✅ Proxy Ticket obtained for {target_service}: {proxy_ticket[:20]}...")
                return proxy_ticket, None
            else:
                return None, "Could not extract proxy ticket from response"
        else:
            error_match = re.search(r'<cas:authenticationFailure[^>]*>(.*?)</cas:authenticationFailure>', response.text, re.DOTALL)
            error_msg = error_match.group(1) if error_match else response.text
            return None, f"Proxy ticket request failed: {error_msg}"
            
    except Exception as e:
        return None, f"Error getting proxy ticket: {str(e)}"

@app.route('/payments')
def payments():
    """Muestra los pagos favoritos llamando a la API protegida por CAS"""
    if not session.get('authenticated'):
        return redirect(url_for('login'))
    
    username = session.get('username')
    
    # Configurar headers para la llamada a APIM
    # Usamos X-Bypass-CAS-Auth para indicar que venimos de un servicio de confianza
    headers = {
        'X-Bypass-CAS-Auth': 'true',
        'Ocp-Apim-Subscription-Key': APIM_SUBSCRIPTION_KEY
    }
    
    payments_data = []
    error_message = None
    
    try:
        # Llamar a la API de Favorite Payments a través de APIM
        response = requests.get(FAVORITE_PAYMENTS_API, headers=headers, timeout=10)
        
        if response.status_code == 200:
            payments_data = response.json()
        else:
            error_message = f"Error al obtener pagos: {response.status_code} - {response.text}"
    except Exception as e:
        error_message = f"Error al conectar con la API: {str(e)}"
    
    # Template para mostrar los pagos
    payments_template = '''
<!DOCTYPE html>
<html>
<head>
    <title>Pagos Favoritos - CAS Demo</title>
    <style>
        body {
            font-family: Arial, sans-serif;
            max-width: 1200px;
            margin: 50px auto;
            padding: 20px;
            background: #f5f5f5;
        }
        .container {
            background: white;
            padding: 30px;
            border-radius: 8px;
            box-shadow: 0 2px 4px rgba(0,0,0,0.1);
        }
        .header {
            display: flex;
            justify-content: space-between;
            align-items: center;
            margin-bottom: 20px;
        }
        .btn {
            display: inline-block;
            padding: 10px 20px;
            margin: 5px;
            background: #2196F3;
            color: white;
            text-decoration: none;
            border-radius: 4px;
        }
        table {
            width: 100%;
            border-collapse: collapse;
            margin-top: 20px;
        }
        th, td {
            padding: 12px;
            text-align: left;
            border-bottom: 1px solid #ddd;
        }
        th {
            background-color: #2196F3;
            color: white;
        }
        tr:hover {
            background-color: #f5f5f5;
        }
        .error {
            background: #ffebee;
            color: #c62828;
            padding: 15px;
            border-radius: 4px;
            margin: 20px 0;
        }
        .success {
            background: #e8f5e9;
            color: #2e7d32;
            padding: 15px;
            border-radius: 4px;
            margin: 20px 0;
        }
        .empty {
            text-align: center;
            padding: 40px;
            color: #666;
        }
    </style>
</head>
<body>
    <div class="container">
        <div class="header">
            <div>
                <h1>💳 Pagos Favoritos</h1>
                <p>Usuario autenticado: <strong>{{ username }}</strong></p>
            </div>
            <div>
                <a href="{{ url_for('home') }}" class="btn">Volver al Inicio</a>
            </div>
        </div>
        
        {% if error_message %}
            <div class="error">
                <strong>⚠️ Error:</strong> {{ error_message }}
            </div>
        {% elif payments_data %}
            <div class="success">
                ✅ Se encontraron {{ payments_data|length }} pago(s) favorito(s)
            </div>
            
            <table>
                <thead>
                    <tr>
                        <th>ID</th>
                        <th>Institución</th>
                        <th>Monto</th>
                        <th>Última Fecha de Pago</th>
                    </tr>
                </thead>
                <tbody>
                    {% for payment in payments_data %}
                    <tr>
                        <td>{{ payment.id }}</td>
                        <td>{{ payment.institucion }}</td>
                        <td>${{ "%.2f"|format(payment.monto) }}</td>
                        <td>{{ payment.ultima_fecha_pago }}</td>
                    </tr>
                    {% endfor %}
                </tbody>
            </table>
        {% else %}
            <div class="empty">
                <h3>No hay pagos favoritos registrados</h3>
                <p>Aún no tienes pagos guardados en tu lista de favoritos.</p>
            </div>
        {% endif %}
        
        <hr style="margin-top: 30px;">
        <p style="color: #666; font-size: 14px;">
            API URL: <code>{{ api_url }}</code><br>
            Autenticado como: <strong>{{ username }}</strong>
        </p>
        <p class="text-muted">
            API: <code>{{ api_url }}</code>
        </p>
    </div>
</body>
</html>
    '''
    
    return render_template_string(
        payments_template,
        username=username,
        payments_data=payments_data,
        error_message=error_message,
        api_url=FAVORITE_PAYMENTS_API
    )

@app.route('/health')
def health():
    """Health check endpoint"""
    redis_status = 'connected' if redis_client else 'not_configured'
    
    # Test Redis connection
    if redis_client:
        try:
            redis_client.ping()
            redis_status = 'healthy'
        except:
            redis_status = 'unhealthy'
    
    return {
        'status': 'healthy',
        'cas_server': CAS_SERVER,
        'redis': redis_status
    }, 200

@app.route('/payments-with-cas-ticket')
def payments_with_cas_ticket():
    """Llama a la API usando el ticket CAS (para probar autenticación CAS en APIM)"""
    if not session.get('authenticated'):
        return redirect(url_for('login'))
    
    username = session.get('username')
    
    # Obtener Proxy Ticket para llamar a APIM
    apim_service_url = f"{APIM_URL}/favorite-payments-api"
    proxy_ticket, error = get_proxy_ticket(apim_service_url)
    
    if error:
        return f'''<html><body style='font-family: Arial; padding: 20px;'>
        <h2>❌ Error al obtener Proxy Ticket</h2>
        <p style='color: red;'>{error}</p>
        <a href='{url_for('home')}'>Volver al Inicio</a>
        </body></html>'''
    
    # Configurar headers con el Proxy Ticket
    headers = {
        'Authorization': f'Bearer {proxy_ticket}',
        'Ocp-Apim-Subscription-Key': APIM_SUBSCRIPTION_KEY
    }
    
    payments_data = []
    error_message = None
    ticket_info = None
    
    try:
        # Llamar a la API de Favorite Payments a través de APIM
        response = requests.get(FAVORITE_PAYMENTS_API, headers=headers, timeout=10)
        
        ticket_info = {
            'ticket': proxy_ticket[:30] + '...' if len(proxy_ticket) > 30 else proxy_ticket,
            'ticket_type': 'Proxy Ticket (PT)',
            'status_code': response.status_code,
            'authenticated_user': response.headers.get('X-Authenticated-User', 'N/A'),
            'target_service': apim_service_url
        }
        
        if response.status_code == 200:
            payments_data = response.json()
        elif response.status_code == 401:
            error_message = f"Error al obtener pagos: {response.status_code} - {response.text}"
        else:
            error_message = f"Error al obtener pagos: {response.status_code} - {response.text}"
    except Exception as e:
        error_message = f"Error al conectar con la API: {str(e)}"
    
    # Template para mostrar los pagos con información del ticket
    template = '''
<!DOCTYPE html>
<html>
<head>
    <title>Pagos Favoritos - Autenticación CAS</title>
    <style>
        body { font-family: Arial, sans-serif; max-width: 1200px; margin: 0 auto; padding: 20px; background-color: #f5f5f5; }
        .header { background-color: #28a745; color: white; padding: 20px; border-radius: 8px; margin-bottom: 20px; }
        .info-box { background-color: #d1ecf1; border: 1px solid #bee5eb; padding: 15px; border-radius: 5px; margin-bottom: 20px; }
        .info-box h3 { margin-top: 0; color: #0c5460; }
        .info-box code { background-color: #fff; padding: 2px 6px; border-radius: 3px; }
        table { width: 100%; border-collapse: collapse; background-color: white; box-shadow: 0 2px 4px rgba(0,0,0,0.1); }
        th { background-color: #007bff; color: white; padding: 12px; text-align: left; }
        td { padding: 12px; border-bottom: 1px solid #ddd; }
        tr:hover { background-color: #f8f9fa; }
        .error { background-color: #f8d7da; border: 1px solid #f5c6cb; color: #721c24; padding: 15px; border-radius: 5px; margin-bottom: 20px; }
        .success { background-color: #d4edda; border: 1px solid #c3e6cb; color: #155724; padding: 15px; border-radius: 5px; margin-bottom: 20px; }
        .btn { display: inline-block; padding: 10px 20px; background-color: #007bff; color: white; text-decoration: none; border-radius: 5px; margin-right: 10px; }
        .btn-secondary { background-color: #6c757d; }
    </style>
</head>
<body>
    <div class="header">
        <h1>💳 Pagos Favoritos</h1>
        <p>Modo: <strong>Autenticación CAS con Ticket</strong></p>
        <p>Usuario: <strong>{{ username }}</strong></p>
    </div>
    
    {% if ticket_info %}
    <div class="info-box">
        <h3>📋 Información de Autenticación CAS</h3>
        <p><strong>Tipo de Ticket:</strong> <code>{{ ticket_info.ticket_type }}</code></p>
        <p><strong>Ticket:</strong> <code>{{ ticket_info.ticket }}</code></p>
        <p><strong>Servicio Target:</strong> <code>{{ ticket_info.target_service }}</code></p>
        <p><strong>Estado HTTP:</strong> <code>{{ ticket_info.status_code }}</code></p>
        <p><strong>Usuario Autenticado (desde APIM):</strong> <code>{{ ticket_info.authenticated_user }}</code></p>
        <p><strong>Endpoint:</strong> <code>{{ api_url }}</code></p>
    </div>
    {% endif %}
    
    {% if error_message %}
    <div class="error">
        <strong>⚠️ Error:</strong> {{ error_message }}
    </div>
    {% endif %}
    
    {% if payments_data %}
    <div class="success">
        <strong>✓ Autenticación CAS exitosa!</strong> Se encontraron {{ payments_data|length }} pagos.
    </div>
    <table>
        <thead>
            <tr>
                <th>ID</th>
                <th>Institución</th>
                <th>Monto</th>
                <th>Última Fecha de Pago</th>
            </tr>
        </thead>
        <tbody>
            {% for payment in payments_data %}
            <tr>
                <td>{{ payment.id }}</td>
                <td>{{ payment.institucion }}</td>
                <td>${{ "%.2f"|format(payment.monto) }}</td>
                <td>{{ payment.ultima_fecha_pago }}</td>
            </tr>
            {% endfor %}
        </tbody>
    </table>
    {% endif %}
    
    <div style="margin-top: 20px;">
        <a href="{{ url_for('home') }}" class="btn">Volver al Inicio</a>
        <a href="{{ url_for('payments') }}" class="btn btn-secondary">Ver Pagos (con Bypass)</a>
    </div>
</body>
</html>
    '''
    
    return render_template_string(
        template,
        username=username,
        payments_data=payments_data,
        error_message=error_message,
        ticket_info=ticket_info,
        api_url=FAVORITE_PAYMENTS_API
    )

@app.route('/get-api-ticket')
def get_api_ticket():
    """Redirige a CAS para obtener un ticket fresco específico para llamar a la API"""
    if not session.get('authenticated'):
        return redirect(url_for('login'))
    
    # Redirigir a CAS con nuestra URL de callback
    callback_url = url_for('api_ticket_callback', _external=True)
    cas_login_url = f"{CAS_SERVER}/login?{urlencode({'service': callback_url})}"
    return redirect(cas_login_url)

@app.route('/api-ticket-callback')
def api_ticket_callback():
    """Callback para recibir el ticket fresco de CAS"""
    ticket = request.args.get('ticket')
    
    if not ticket:
        return "Error: No se recibió ticket de CAS", 400
    
    # Validar el ticket contra CAS
    callback_url = url_for('api_ticket_callback', _external=True)
    validate_url = f"{CAS_SERVER}/serviceValidate"
    
    try:
        response = requests.get(validate_url, params={
            'service': callback_url,
            'ticket': ticket
        })
        
        if 'authenticationSuccess' in response.text:
            # Guardar el ticket fresco en la sesión
            session['api_ticket'] = ticket
            return redirect(url_for('payments_with_cas_ticket'))
        else:
            return f"Error: Ticket inválido<br><pre>{response.text}</pre>", 400
    except Exception as e:
        return f"Error al validar ticket: {str(e)}", 500

if __name__ == '__main__':
    port = int(os.environ.get('PORT', 5000))
    app.run(host='0.0.0.0', port=port, debug=True)
