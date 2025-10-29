# Aplicación gestionada por Opentofu con Google Cloud: Sistema de Gestión de Inventario Escalable

El presente proyecto consiste en el desarrollo de una aplicación orientada a la gestión integral del inventario de productos de una empresa. La aplicación permite realizar operaciones de registro, actualización, consulta y eliminación de productos, garantizando la consistencia y disponibilidad de los datos en entornos concurrentes. Está diseñada para soportar múltiples usuarios de manera simultánea y aprovechar las capacidades de escalabilidad y alta disponibilidad que ofrece Kubernetes (K8s), asegurando un funcionamiento continuo y eficiente incluso ante picos de carga o fallos en alguno de los servicios.

## **Descripción de microservicios**

La arquitectura de la aplicación se organiza bajo un esquema de **microservicios**, con la finalidad de mantener cada componente modular, independiente y escalable. Los principales microservicios implementados son:

- **Frontend:** Desarrollado con **React JS**, este microservicio se encarga de la interfaz de usuario y de la comunicación con los servicios de backend. Facilita la interacción de los usuarios con el sistema y presenta la información de manera clara y dinámica.

- **Data-service:** Implementado en **Node.js**, se encarga de la búsqueda, filtrado y recuperación eficiente de los productos almacenados en la base de datos. Su independencia permite escalar este servicio de manera autónoma según la demanda de consultas.

- **Backend-service:** También desarrollado en **Node.js**, este microservicio gestiona la adición, modificación y eliminación de productos, asegurando la integridad de las transacciones y operaciones de inventario.

La separación en microservicios permite que cada componente pueda ser replicado, actualizado o escalado de manera independiente, facilitando la **resiliencia y disponibilidad del sistema** en entornos productivos.

## **Herramientas utilizadas**

1.  **OpenTofu:**
    Se seleccionó como la herramienta principal de **Infraestructura como Código (IaC) de código abierto**. Se utilizó para definir y provisionar de manera automatizada y reproducible toda la infraestructura base en Google Cloud, incluyendo el clúster de GKE Autopilot, la VPC y las subredes.

2.  **Google Cloud Platform (GCP):**
    Se eligió como el **proveedor de la nube** debido a su robusto servicio administrado de Kubernetes (GKE) y la disponibilidad de una prueba gratuita (Free Trial), que permitió realizar el escenario completo y las pruebas de autoescalado sin incurrir en costos.

3.  **Google Kubernetes Engine (GKE) Autopilot:**
    En lugar de crear y gestionar manualmente máquinas virtuales, se optó por GKE Autopilot. Este servicio administrado provee el clúster de Kubernetes y se encarga automáticamente del **autoescalado de infraestructura (Nodos)**, provisionando o eliminando VMs según la demanda de los pods. Esto nos permitió demostrar el autoescalado a nivel de infraestructura.

4.  **Docker:**
    Permitió empaquetar cada microservicio (frontend, backend, data-service) en contenedores ligeros y portables. El uso de un registro público como **Docker Hub** facilitó que GKE descargara y desplegara las imágenes actualizadas de la aplicación de forma ágil.

5.  **Kubernetes (K8s):**
    Se utilizó como el orquestador de contenedores _dentro_ de GKE para gestionar la aplicación. Específicamente, se usaron:

    - **Deployments:** Para definir el estado deseado y la plantilla de los microservicios.
    - **Services (ClusterIP y LoadBalancer):** Para la comunicación interna entre servicios y para exponer el `frontend` a internet con una IP pública.
    - **HorizontalPodAutoscaler (HPA):** Esta fue la herramienta clave para demostrar el **autoescalado de aplicación (Pods)**, permitiendo crear o eliminar réplicas de los _backends_ automáticamente basado en el uso de CPU.

6.  **Nginx:**
    Se utilizó como servidor web y **proxy inverso** dentro del contenedor del `frontend`. Esto permitió servir la aplicación de React y, a la vez, redirigir las peticiones (`/api` y `/searchapi`) a los servicios de backend (`ClusterIP`), solucionando problemas de CORS y ocultando la arquitectura interna.

7.  **MongoDB:**
    Se seleccionó como la base de datos NoSQL para la aplicación. Su despliegue en Kubernetes se configuró utilizando un **PersistentVolumeClaim (PVC)**. Esto permitió a GKE provisionar un disco de red persistente, asegurando que los datos de la base de datos **persistan** incluso si el pod de Mongo es reiniciado, eliminado o reprogramado. Esta persistencia fue fundamental para probar el ciclo de "apagar" (borrando los `Deployments`) y "prender" (re-aplicando los `Deployments`), demostrando que la aplicación retuvo sus datos exitosamente.

8.  **Apache Bench (`ab`):**
    Herramienta de línea de comandos empleada para **generar la prueba de carga** (load testing). Al simular cientos de peticiones concurrentes contra los _endpoints_ del `frontend` (que redirigía a los _backends_), se logró aumentar el uso de CPU en los pods de `backend` y `data-service`, disparando exitosamente el autoescalado monitoreado en el HPA.

---

## **Ejecución Local (Desarrollo)**

**Importante:** El código del `frontend` (`App.jsx`) está configurado para usar rutas relativas (ej. `/api/items`), asumiendo que un proxy Nginx las redirige. Para que funcione en desarrollo local, deberás:

- **Modificar temporalmente** el `App.jsx` para apuntar a `http://localhost:4000` y `http://localhost:4001`.

- **Backend (API Principal):**

```bash
# Requiere un archivo .env con MONGO_URI
cd backend
npm install
npm run start
# El servicio correrá en http://localhost:4000
```

- **Data-Service (Servicio de Búsqueda):**

```bash
# Requiere un archivo .env con MONGO_URI
cd data-service
npm install
npm run start
# El servicio correrá en http://localhost:4001
```

- **Frontend (React):**

```bash
cd frontend
npm install
npm run dev
# La aplicación se abrirá en http://localhost:3000
```

![](.docs/web.png)

---

## **Compilación y Publicación de Imágenes (Docker)**

Una vez que el desarrollo local está verificado, el siguiente paso es empaquetar las aplicaciones en contenedores y subirlas a un registro en la nube (Docker Hub) para que GKE pueda acceder a ellas.

Este proceso utiliza los `Dockerfiles` definidos en cada proyecto, incluyendo el **multi-stage build** del frontend, que compila la aplicación React y copia solo los archivos estáticos finales a una imagen de Nginx.

- Construir y subir el Backend

```bash
docker build -t shinjimc/backend:latest .
docker push shinjimc/backend:latest
```

- Construir y subir el Data-Service

```bash
docker build -t shinjimc/data-service:latest .
docker push shinjimc/data-service:latest
```

- Construir (multi-stage) y subir el Frontend

```bash
docker build -t shinjimc/frontend:latest .
docker push shinjimc/frontend:latest
```

---

## **Configuración archivos YAML**

### 1. MongoDB (Base de Datos)

Se definen los tres componentes necesarios para ejecutar una base de datos con estado (stateful) en Kubernetes.

#### `k8s/mongo-pvc.yaml`

Define un **PersistentVolumeClaim (PVC)**. Esta es la solicitud de almacenamiento.

- Reserva **1 GiB** de espacio en disco (`storage: 1Gi`) en Google Cloud.
- Se usa para que los datos de MongoDB **persistan** (no se borren) aunque el pod de Mongo se reinicie o se mueva a otra máquina.

```yaml
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: mongo-pvc
spec:
  accessModes:
    - ReadWriteOnce
  resources:
    requests:
      storage: 1Gi
```

#### `k8s/mongo-deployment.yaml`

Define el **Deployment** (el contenedor) para el servidor de MongoDB.

- Asegura que siempre haya `replicas: 1` del pod.
- Usa la imagen oficial `mongo:6.0`.
- Pasa las variables de entorno `MONGO_INITDB_ROOT_USERNAME` y `MONGO_INITDB_ROOT_PASSWORD` para crear el usuario **admin** con contraseña **adminpass** al iniciarse.
- Define `resources` (CPU/RAM) para GKE Autopilot.
- Utiliza `volumeMounts` para "montar" el disco en la ruta `/data/db`, que es donde Mongo guarda sus archivos.
- La sección `volumes` vincula ese montaje al `persistentVolumeClaim` llamado `mongo-pvc`.

```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: mongo
spec:
  replicas: 1
  selector:
    matchLabels:
      app: mongo
  template:
    metadata:
      labels:
        app: mongo
    spec:
      containers:
        - name: mongo
          image: mongo:6.0
          ports:
            - containerPort: 27017
          env:
            - name: MONGO_INITDB_ROOT_USERNAME
              value: admin
            - name: MONGO_INITDB_ROOT_PASSWORD
              value: adminpass
          resources:
            requests:
              cpu: "100m"
              memory: "256Mi"
            limits:
              cpu: "250m"
              memory: "512Mi"
          volumeMounts:
            - name: mongo-storage
              mountPath: /data/db
      volumes:
        - name: mongo-storage
          persistentVolumeClaim:
            claimName: mongo-pvc
```

#### `k8s/mongo-service.yaml`

Define el **Service** para la comunicación interna.

- Es de tipo `ClusterIP` (el valor por defecto), lo que significa que **no es accesible desde internet**.
- Proporciona un nombre DNS interno estable (`mongo`) para que otros pods (como el `backend` y `data-service`) puedan encontrarlo en el puerto `27017`, sin importar en qué IP interna esté corriendo el pod.

```yaml
apiVersion: v1
kind: Service
metadata:
  name: mongo
spec:
  selector:
    app: mongo
  ports:
    - protocol: TCP
      port: 27017
      targetPort: 27017
```

---

### 2. Backend (API Principal)

Componentes del microservicio principal de la API (CRUD).

#### `k8s/backend-deployment.yaml`

Define el **Deployment** para el microservicio `backend`.

- Usa la imagen `shinjimc/backend:latest` de Docker Hub.
- Pasa la cadena de conexión de MongoDB (`MONGO_URI`) como variable de entorno. Nótese que se conecta usando el nombre del servicio de Mongo: `mongodb://admin:adminpass@mongo:27017/...`.
- Define `resources` (CPU/RAM) bajos, optimizados para GKE Autopilot y para permitir un escalado rápido.

```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: backend
spec:
  replicas: 1
  selector:
    matchLabels:
      app: backend
  template:
    metadata:
      labels:
        app: backend
    spec:
      containers:
        - name: backend
          image: shinjimc/backend:latest
          imagePullPolicy: IfNotPresent
          ports:
            - containerPort: 4000
          env:
            - name: MONGO_URI
              value: mongodb://admin:adminpass@mongo:27017/test?authSource=admin
          resources:
            requests:
              cpu: "50m"
              memory: "128Mi"
            limits:
              cpu: "100m"
              memory: "256Mi"
```

#### `k8s/backend-service.yaml`

Define el **Service** interno para el `backend`.

- Tipo `ClusterIP`, por lo que solo es accesible desde dentro del clúster.
- Proporciona el nombre DNS `backend` en el puerto `4000`.
- El único que hablará con este servicio será el proxy Nginx del `frontend`.

```yaml
apiVersion: v1
kind: Service
metadata:
  name: backend
spec:
  type: ClusterIP
  selector:
    app: backend
  ports:
    - protocol: TCP
      port: 4000
      targetPort: 4000
```

#### `k8s/backend-hpa.yaml`

Define el **HorizontalPodAutoscaler (HPA)**. Este es el recurso clave para el autoescalado.

- Apunta al `Deployment/backend`.
- Configura el escalado para que ocurra entre `minReplicas: 1` y `maxReplicas: 3`.
- La métrica de disparo (`target`) es `averageUtilization: 50` de CPU. Si la CPU promedio de todos los pods de `backend` supera el 50%, el HPA ordenará la creación de un nuevo pod (hasta 3).

```yaml
apiVersion: autoscaling/v2
kind: HorizontalPodAutoscaler
metadata:
  name: backend-hpa
spec:
  scaleTargetRef:
    apiVersion: apps/v1
    kind: Deployment
    name: backend
  minReplicas: 1
  maxReplicas: 3
  metrics:
    - type: Resource
      resource:
        name: cpu
        target:
          type: Utilization
          averageUtilization: 50
```

---

### 3. Data-Service (API de Búsqueda)

Componentes del microservicio de búsqueda. Su estructura es casi idéntica a la del `backend`.

#### `k8s/dataservice-deployment.yaml`

Define el **Deployment** para el `data-service`.

- Usa la imagen `shinjimc/data-service:latest`.
- Se conecta a la misma base de datos `mongo`.
- Define `resources` (CPU/RAM) bajos.

```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: data-service
spec:
  replicas: 1
  selector:
    matchLabels:
      app: data-service
  template:
    metadata:
      labels:
        app: data-service
    spec:
      containers:
        - name: data-service
          image: shinjimc/data-service:latest
          imagePullPolicy: IfNotPresent
          ports:
            - containerPort: 4001
          env:
            - name: MONGO_URI
              value: mongodb://admin:adminpass@mongo:27017/test?authSource=admin
          resources:
            requests:
              cpu: "50m"
              memory: "128Mi"
            limits:
              cpu: "100m"
              memory: "256Mi"
```

#### `k8s/dataservice-service.yaml`

Define el **Service** interno para el `data-service`.

- Tipo `ClusterIP`.
- Proporciona el nombre DNS `data-service` en el puerto `4001` para que Nginx pueda encontrarlo.

```yaml
apiVersion: v1
kind: Service
metadata:
  name: data-service
spec:
  type: ClusterIP
  selector:
    app: data-service
  ports:
    - protocol: TCP
      port: 4001
      targetPort: 4001
```

#### `k8s/dataservice-hpa.yaml`

Define el **HPA** para el `data-service`.

- Apunta al `Deployment/data-service`.
- Configura el mismo comportamiento de autoescalado que el `backend` (1 a 3 pods basado en 50% de CPU).

```yaml
apiVersion: autoscaling/v2
kind: HorizontalPodAutoscaler
metadata:
  name: dataservice-hpa
spec:
  scaleTargetRef:
    apiVersion: apps/v1
    kind: Deployment
    name: data-service
  minReplicas: 1
  maxReplicas: 3
  metrics:
    - type: Resource
      resource:
        name: cpu
        target:
          type: Utilization
          averageUtilization: 50
```

---

### 4. Frontend (Aplicación Web y Proxy)

Componentes de la interfaz de usuario (React) y el proxy inverso (Nginx) que la sirve.

#### `k8s/nginx-conf.yaml`

Define un **ConfigMap**. Esto es un objeto que almacena archivos de configuración.

- Contiene un archivo llamado `default.conf`, que es la configuración del **proxy inverso de Nginx**.
- `location /`: Sirve los archivos estáticos de React.
- `location /api/`: Redirige todo el tráfico que pide `/api/` al servicio `backend` (`proxy_pass http://backend:4000/`).
- `location /searchapi/`: Redirige todo el tráfico que pide `/searchapi/` al servicio `data-service` (`proxy_pass http://data-service:4001/`).
- Esto soluciona los problemas de CORS y oculta la arquitectura interna.

```yaml
apiVersion: v1
kind: ConfigMap
metadata:
  name: frontend-nginx-conf
data:
  default.conf: |
    server {
      listen 80;
      server_name localhost;

      location / {
        root /usr/share/nginx/html;
        index index.html index.htm;
        try_files $uri $uri/ /index.html;
      }

      location /api/ {
        proxy_pass http://backend:4000/;
        rewrite /api/(.*) /$1 break;
      }

      location /searchapi/ {
        proxy_pass http://data-service:4001/;
        rewrite /searchapi/(.*) /$1 break;
      }
    }
```

#### `k8s/frontend-deployment.yaml`

Define el **Deployment** para el `frontend`.

- Usa la imagen `shinjimc/frontend:latest`, que contiene tanto la app de React como el servidor Nginx.
- `imagePullPolicy: Always`: Obliga a Kubernetes a descargar la imagen más reciente cada vez que se crea el pod, asegurando que los cambios en React se reflejen.
- Usa `volumes` y `volumeMounts` para tomar el archivo `default.conf` del `ConfigMap` y "montarlo" dentro del pod de Nginx, reemplazando su configuración por defecto.

```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: frontend
spec:
  replicas: 1
  selector:
    matchLabels:
      app: frontend
  template:
    metadata:
      labels:
        app: frontend
    spec:
      containers:
        - name: frontend
          image: shinjimc/frontend:latest
          imagePullPolicy: Always
          ports:
            - containerPort: 80
          resources:
            requests:
              cpu: "50m"
              memory: "128Mi"
            limits:
              cpu: "100m"
              memory: "256Mi"
          volumeMounts:
            - name: nginx-config
              mountPath: /etc/nginx/conf.d/default.conf
              subPath: default.conf
      volumes:
        - name: nginx-config
          configMap:
            name: frontend-nginx-conf
            items:
              - key: default.conf
                path: default.conf
```

#### `k8s/frontend-service.yaml`

Define el **Service** público para el `frontend`.

- Es el **único** servicio de tipo `LoadBalancer`.
- Esto le pide a Google Cloud que cree un balanceador de carga y le asigne una **IP pública (External-IP)**.
- Es el único punto de entrada a toda la aplicación. Todo el tráfico de los usuarios llega aquí al puerto `80` y se dirige al pod de Nginx/React.

```yaml
apiVersion: v1
kind: Service
metadata:
  name: frontend
spec:
  type: LoadBalancer
  selector:
    app: frontend
  ports:
    - protocol: TCP
      port: 80
      targetPort: 80
```

---

## **Configuración archivos OpenTofu**

Estos archivos, ubicados en la carpeta `infra/`, definen la infraestructura de nube necesaria para alojar la aplicación.

### `infra/versions.tf`

Define los **proveedores** (plugins) que OpenTofu necesita para interactuar con las APIs de la nube y configura la conexión principal.

1.  **`terraform { required_providers { ... } }`**: Especifica que se necesita el proveedor `hashicorp/google` (totalmente compatible con OpenTofu) en una versión aproximada a la 5.0 (`~> 5.0`).
2.  **`provider "google" { ... }`**: Configura la conexión del proveedor con Google Cloud. Utiliza las variables `var.gcp_project_id` y `var.gcp_region` para autenticarse en el proyecto y la región correctos.

```hcl
terraform {
  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 5.0"
    }
  }
}

provider "google" {
  project = var.gcp_project_id
  region  = var.gcp_region
}
```

### `infra/variables.tf`

Declara las **variables de entrada** que la configuración necesita para ejecutarse. Actúa como una plantilla o definición de los parámetros que se pueden configurar.

- **`variable "gcp_project_id"`**: Define la variable que recibirá el ID del proyecto de Google Cloud.
- **`variable "gcp_region"`**: Define la variable para la región de Google Cloud, asignándole un valor por defecto de `us-central1`.

```hcl
variable "gcp_project_id" {
  description = "El ID de mi proyecto de GCP."
  type        = string
}

variable "gcp_region" {
  description = "Región donde se desplegarán los recursos."
  type        = string
  default     = "us-central1"
}
```

### `infra/terraform.tfvars`

Se **asignan los valores concretos** a las variables definidas en `variables.tf`. Es el archivo que se modifica para cambiar el entorno (por ejemplo, pasar de desarrollo a producción) sin tocar el código de la infraestructura.

- **`gcp_project_id`**: Asigna el ID real del proyecto a utilizar (`mi-app-tofu-123456`).
- **`gcp_region`**: Asigna la región específica (`us-central1`).

```hcl
gcp_project_id = "mi-app-tofu-123456"
gcp_region = "us-central1"
```

---

### `infra/gke.tf`

Archivo principal que define los **recursos de infraestructura** reales que se crearán en Google Cloud.

1.  **`google_project_service "gke_api"`**: Habilita automáticamente la API de "Kubernetes Engine" en el proyecto de GCP. Este es un prerrequisito para poder crear clústeres.
2.  **`google_compute_network "vpc_network"`**: Crea una red Virtual Private Cloud (VPC) personalizada llamada `gke-vpc`. Esto aísla los recursos de la aplicación en una red privada.
3.  **`google_compute_subnetwork "vpc_subnet"`**: Crea una subred llamada `gke-subnet` dentro de la VPC, con un rango de IP (`10.10.0.0/24`) donde vivirán los nodos del clúster.
4.  **`google_container_cluster "primary"`**: Define y crea el clúster de Google Kubernetes Engine (GKE).
    - Se configura en modo **Standard** (esto se logra al _omitir_ el parámetro `enable_autopilot`). Este modo nos da control granular sobre los grupos de VMs (nodos).
    - `node_pool { ... }`: Se define explícitamente el grupo de nodos principal. Es aquí donde se configura el **autoescalado de la infraestructura (Nodos)**.
    - `autoscaling { min_node_count = 1, max_node_count = 4 }`: Esta es la configuración clave de la demostración. Le indica al **Cluster Autoscaler** de GKE que mantenga un mínimo de 1 VM, pero que puede crecer y crear nuevas VMs (hasta un máximo de 4) si la carga de trabajo (Pods) lo requiere.
    - `node_config { ... }`: Especifica el hardware exacto de las VMs que se crearán (`e2-medium`, disco `pd-standard` de 30GB) para optimizar costos y ajustarse a las cuotas de la capa gratuita.
    - `network` y `subnetwork`: Vincula el clúster a la VPC y subred creadas anteriormente.
    - `deletion_protection = false`: Desactiva la protección contra borrado accidental, permitiendo que el comando `tofu destroy` elimine el clúster limpiamente.

```hcl
resource "google_project_service" "gke_api" {
  service = "container.googleapis.com"
}

resource "google_compute_network" "vpc_network" {
  name           
        = "gke-vpc"
  auto_create_subnetworks = false
}

resource "google_compute_subnetwork" "vpc_subnet" {
  name          = "gke-subnet"
  ip_cidr_range = "10.10.0.0/24"
  region        = var.gcp_region
  network       = google_compute_network.vpc_network.id
}

resource "google_container_cluster" "primary" {
  name     = "gke-autoscaling-cluster"
  location = var.gcp_region
  network  = google_compute_network.vpc_network.id
  subnetwork = google_compute_subnetwork.vpc_subnet.id

  node_pool {
    name       = "primary-node-pool"
    node_count = 1
    autoscaling {
      min_node_count = 1
      max_node_count = 4
    }
    node_config {
      machine_type = "e2-medium"
      oauth_scopes = [
        "https://www.googleapis.com/auth/cloud-platform"
      ]
      disk_type = "pd-standard"
      disk_size_gb = 30
    }
  }
 
  depends_on          = [google_project_service.gke_api]
  deletion_protection = false
}
```

---

## **Ejecución en la Nube con OpenTofu**

### 1. Preparación del Entorno Local

Antes de ejecutar OpenTofu, es necesario instalar y configurar las herramientas de línea de comandos de Google Cloud (`gcloud`) y Kubernetes (`kubectl`) en la máquina local.

- Instalación de los SDK de gcloud y kubectl en Fedora

```bash
sudo dnf install google-cloud-cli
sudo dnf install kubectl google-cloud-cli-gke-gcloud-auth-plugin
```

- Inicia sesión en la cuenta de Google Cloud.

```bash
gcloud init
```

- Autentica las herramientas locales (como OpenTofu) para que puedan actuar en nombre del usuario.

```bash
gcloud auth application-default login
```

- Habilita la API de GKE en el proyecto, un prerrequisito para crear clústeres.

```bash
gcloud services enable container.googleapis.com
```

### 2. Creación de la Infraestructura (OpenTofu)

Con el entorno local autenticado, se utiliza OpenTofu para crear la infraestructura definida en los archivos `.tf`.

- Inicializa OpenTofu, descargando el 'provider' de Google.
- Se usa -chdir=infra para ejecutar el comando en la subcarpeta 'infra'.

```bash
tofu -chdir=infra init
```

![alt text](.docs/tofu_init.png)

- Aplica la configuración: OpenTofu lee los archivos .tf y
- presenta un plan para crear la VPC, la subred y el clúster GKE Autopilot.

```bash
tofu -chdir=infra apply
```

Tras confirmar con `yes`, OpenTofu provisiona los recursos en GCP, lo cual toma varios minutos.

![alt text](.docs/tofu_apply_0.png)

![alt text](.docs/tofu_apply_1.png)

![alt text](.docs/tofu_apply_2.png)

### 3. Despliegue de la Aplicación (Kubernetes)

Una vez que el clúster está en línea, se configura `kubectl` para apuntar a él y se despliega la aplicación.

- Obtiene las credenciales del nuevo clúster de GKE y configura kubectl.

```bash
gcloud container clusters get-credentials gke-autoscaling-cluster --region us-central1 --project mi-app-tofu-123456
```

- Aplica todos los archivos YAML de la carpeta 'k8s/'.
- Esto crea todos los Deployments, Services, HPA, PVC y ConfigMap.

```bash
kubectl apply -f k8s/
```

![alt text](.docs/kubectl_apply.png)

### 4. Verificación del Estado Inicial

Se verifica que todos los componentes estén funcionando antes de la prueba de carga.

- Se observa el servicio 'frontend'. Inicialmente, la IP externa figura como <pending> mientras GCP provisiona el LoadBalancer.

```bash
kubectl get service frontend
```

![alt text](.docs/kubectl_frontend.png)

- Se revisan los HorizontalPodAutoscalers (HPA).
- Ambos (backend y data-service) se encuentran en estado de reposo, con 1 réplica actual (REPLICAS: 1).

```bash
kubectl get hpa
```

![alt text](.docs/kubectl_hpa.png)

- Una revisión final muestra todos los pods en estado 'Running' (o estabilizándose) y todos los servicios creados.

```bash
kubectl get pods,services
```

![alt text](.docs/kubectl_get.png)

### 5. Pruebas de Carga y Autoescalado (Scale-Up)

Se utiliza la herramienta Apache Bench (`ab`) para simular carga pesada contra los _endpoints_ de los _backends_ (a través del proxy Nginx del `frontend`).

- Instalación de Apache Bench en Fedora

```bash
sudo dnf install httpd-tools
```

### Prueba 1: Carga contra el Data-Service (ruta /searchapi/)

```bash
ab -n 1000 -c 20 "http://{IP_FRONTEND}/searchapi/search?q=a"
```

Como resultado, el `dataservice-hpa` detecta el aumento de CPU por encima del 50% y escala las réplicas de 1 a 3 (el máximo configurado).

![alt text](.docs/hpa_test1.png)

```bash
ab -n 5000 -c 30 "http://{IP_FRONTEND}/searchapi/search?q=a"
```

Paralelamente, se puede observar con `kubectl get pods --watch` cómo Kubernetes crea los nuevos pods del **data-service** (en este caso, `...b7fqs` y `...dwh7m`) para manejar la demanda.

![alt text](.docs/nodo_test1.png)

```bash
ab -t 300 -c 200 "http://{IP_FRONTEND}/searchapi/search?q=a"
```

![alt text](.docs/vms_1.png)

### Prueba 2: Carga contra el Backend (ruta /api/)

```bash
ab -n 1000 -c 20 "http://{IP_FRONTEND}/api/items"
```

De igual manera, el `backend-hpa` reacciona a la carga y escala sus réplicas a 3.

![alt text](.docs/hpa_test2.png)

```bash
ab -n 5000 -c 30 "http://{IP_FRONTEND}/api/items"
```

Paralelamente, se puede observar con `kubectl get pods --watch` cómo Kubernetes crea los nuevos pods del **backend** (en este caso, `...jhhgx` y `...x9nsv`) para manejar la demanda.

![alt text](.docs/nodo_test2.png)

### Análisis: Autoescalado de Nodos (VMs) - El Cluster Autoscaler

Las pruebas 1 y 2 demuestran el **autoescalado de Pods (HPA)**. Sin embargo, cuando la carga es lo suficientemente alta y sostenida (como el comando `ab -t 300 -c 200`), el HPA intentará crear tantas réplicas que **ya no cabrán en las VMs existentes**.

Es en este momento cuando entra en acción el **Cluster Autoscaler** de GKE, la funcionalidad que definimos en `gke.tf` con `max_node_count = 4`.

1.  El HPA crea Pods (ej. el pod nº 10, 11, 12...).
2.  La primera VM está llena. Los nuevos Pods quedan en estado `Pending`.
3.  El Cluster Autoscaler detecta estos Pods `Pending` y da la orden a Google Cloud de crear una **nueva VM (Nodo)**.
4.  Este proceso se repite hasta que todos los Pods tengan un lugar donde ejecutarse, o se alcance el límite máximo de 4 VMs.

Una vez que la carga máxima se mantiene durante varios minutos, podemos verificar en la consola de Google Cloud (Compute Engine \> Instancias de VM) que el Cluster Autoscaler ha provisionado con éxito los 4 nodos (VMs) que definimos como máximo en nuestro `node_pool` de OpenTofu.

![](.docs/vms_cloud.png)

En los gráficos de monitorización del clúster de GKE, se puede observar la correlación directa entre la carga y la infraestructura. Se puede apreciar claramente el momento en el tiempo en que el sistema crea la 4ª VM para manejar la demanda de CPU.

![](.docs/metrics_vms.png)

### 6. Desescalado (Scale-Down)

Una vez que las pruebas de carga finalizan, la CPU de los pods vuelve a bajar. El HPA detecta esta inactividad y, tras un período de enfriamiento (5 minutos), reduce automáticamente las réplicas de 3 a 1.

Para forzar el desescalado manualmente de forma inmediata, se pueden usar los siguientes comandos:

```bash
kubectl scale deployment backend --replicas=1
kubectl scale deployment data-service --replicas=1
```

![alt text](.docs/hpa_1.png)

### 7. Limpieza Total

Para detener todos los costos en Google Cloud, se deben eliminar los recursos de Kubernetes (especialmente los `LoadBalancer` y `PersistentVolumeClaim`) y luego destruir la infraestructura de OpenTofu.

- Elimina todos los componentes de la aplicación del clúster

```bash
kubectl delete -f k8s/
```

- Destruye toda la infraestructura (Clúster GKE, VPC, etc.)

```bash
tofu -chdir=infra destroy
```

![alt text](.docs/tofu_destroy.png)

---

## **Conclusiones**

### OpenTofu: Una Elección Estratégica de IaC Abierta

La selección de OpenTofu como herramienta de Infraestructura como Código (IaC) fue una decisión deliberada para **evitar el ecosistema de Terraform** y su restrictiva licencia BSL (Business Source License). El objetivo era construir sobre una base tecnológica que no solo fuera funcionalmente robusta, sino también **verdaderamente _open-source_**, garantizando la libertad de uso y la gobernanza comunitaria a largo plazo, algo que Terraform ya no ofrece.

Si bien OpenTofu se originó como un _fork_ de Terraform (pre-BSL), ya no es un simple clon; es un proyecto independiente bajo el paraguas de la Linux Foundation que está evolucionando en una dirección diferente, priorizando la estabilidad y las características solicitadas por la comunidad.

| Característica          | **OpenTofu (La Elección del Proyecto)**                                                                                                             | **Terraform**                                                                                                       |
| :---------------------- | :-------------------------------------------------------------------------------------------------------------------------------------------------- | :------------------------------------------------------------------------------------------------------------------ |
| **Licencia**            | **MPL 2.0 (FOSS)**. Garantiza que siempre será _open source_.                                                                                       | **BSL 1.1**. Restringe el uso comercial competitivo. No es _open source_.                                           |
| **Gobernanza**          | **Comunitaria**. Dirigida por la Linux Foundation y múltiples empresas.                                                                             | **Corporativa**. Dirigida y controlada únicamente por HashiCorp.                                                    |
| **Cifrado de Estado**   | **Soporta cifrado del lado del cliente**. Los secretos en el archivo `.tfstate` pueden ser encriptados _antes_ de enviarlos al _backend_ (ej. GCS). | **Solo cifrado del lado del servidor**. Depende 100% de la encriptación del _backend_ (ej. la encriptación de GCS). |
| **Registro (Registry)** | Está construyendo un registro público y abierto, gobernado por la comunidad.                                                                        | El _registry_ principal es propietario y controlado por HashiCorp.                                                  |
| **Evolución**           | Impulsada por la estabilidad y las necesidades de la comunidad (ej. mejoras en `testing`, funciones definidas por el proveedor).                    | Impulsada por los objetivos comerciales de HashiCorp (ej. integración con Terraform Cloud).                         |

### Beneficios Prácticos de OpenTofu en el Proyecto

Aunque el lenguaje (HCL) es actualmente compatible, la elección de OpenTofu aportó beneficios tangibles:

- **Curva de Aprendizaje Cero con Beneficios de Licencia:** Se pudo aprovechar toda la madurez del lenguaje HCL y el ecosistema de _providers_ (como `hashicorp/google`) sin quedar "atrapado" en la licencia BSL de Terraform. Esto permitió una implementación rápida y efectiva.
- **Gestión de Infraestructura como Código Pura:** El proyecto demostró una clara separación de responsabilidades. OpenTofu se utilizó exclusivamente para su propósito principal: **gestionar la infraestructura de nube** (el clúster de GKE, la VPC, la API).
- **Compatibilidad con el Ecosistema Nativo de la Nube:** OpenTofu no interfirió con las herramientas estándar de Kubernetes. Una vez que OpenTofu `apply` creó el clúster, la gestión de la _aplicación_ se transfirió limpiamente a `kubectl`, que es la herramienta nativa para ese trabajo (desplegar YAMLs, `Services`, `HPA`, etc.).

### OpenTofu como Habilitador del Autoescalado

El proyecto demostró exitosamente el autoescalado en dos niveles distintos, y OpenTofu fue el **habilitador fundamental** de ambos:

- **Autoescalado de Infraestructura (Nodos):** El autoescalado no es una característica de OpenTofu en sí, sino del recurso que **provisiona**. Al definir `enable_autopilot = true` en el recurso `google_container_cluster`, OpenTofu instruyó a GCP para que creara un clúster GKE Autopilot. Este clúster gestiona de forma nativa el escalado de nodos (VMs), lo cual se evidenció cuando el clúster intentó crecer (y falló debido a la cuota) al necesitar más espacio.
- **Autoescalado de Aplicación (Pods):** OpenTofu creó la **plataforma (GKE)** necesaria donde los manifiestos `HorizontalPodAutoscaler` (HPA) de Kubernetes pudieron operar. Al crear el clúster, OpenTofu facilitó el entorno donde las pruebas de carga (`ab`) pudieron estresar los _backends_, y los HPA reaccionaron creando y destruyendo pods dinámicamente.

En conclusión, OpenTofu demostró ser la herramienta de IaC ideal para este proyecto. Proporcionó la robustez técnica de HCL para definir una infraestructura de nube elástica y compleja (GKE Autopilot), al tiempo que cumplió con el requisito estratégico de depender de una **herramienta 100% _open-source_ y gobernada por la comunidad**.

---

## Author

- **ShinjiMC** - [GitHub Profile](https://github.com/ShinjiMC)

## License

This project is licensed under the MIT License. See the [LICENSE](LICENSE) file for details.
