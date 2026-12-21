-- Change over time (trends)
SELECT
	DATETRUNC(MONTH,order_date) AS order_date,
	SUM(sales_amount) as total_sales,
	COUNT(DISTINCT customer_key) as total_customers,
	SUM(quantity) as total_quantity
FROM gold.fact_sales
WHERE order_date IS NOT NULL
GROUP BY DATETRUNC(MONTH,order_date)
ORDER BY DATETRUNC(MONTH,order_date)

-- Cumulative analysis
SELECT
	order_date,
	total_sales,
	SUM(total_sales) OVER (ORDER BY order_date) as running_total_sales,
	AVG(total_sales) OVER (ORDER BY order_date) as moving_average
FROM (
SELECT
	DATETRUNC(YEAR, order_date) as order_date,
	SUM(sales_amount) as total_sales,
	AVG(sls_price) as avg_price
FROM gold.fact_sales
WHERE order_date IS NOT NULL
GROUP BY DATETRUNC(YEAR, order_date)
)t 

-- performance analysis
WITH yearly_product_sales AS (
SELECT
	YEAR(f.order_date) as order_year,
	p.product_name,
	SUM(f.sls_price) as current_sales
FROM gold.fact_sales f
LEFT JOIN gold.dim_products p
ON f.product_key = p.product_key
WHERE f.order_date IS NOT NULL
GROUP BY YEAR(f.order_date),
p.product_name
)

SELECT
	order_year,
	product_name,
	current_sales,
	AVG(current_sales) OVER (PARTITION BY product_name) as avg_sales,
	current_sales - AVG(current_sales) OVER (PARTITION BY product_name) as diff_avg,
	CASE
		WHEN current_sales - AVG(current_sales) OVER (PARTITION BY product_name) > 0 THEN 'Above avg'
		WHEN current_sales - AVG(current_sales) OVER (PARTITION BY product_name) < 0 THEN 'Below avg'
		ELSE 'Avg'
	END AS avg_change,
	LAG(current_sales) OVER (PARTITION BY product_name ORDER BY order_year) as py_sales,
	current_sales - LAG(current_sales) OVER (PARTITION BY product_name ORDER BY order_year) as diff_py,
	CASE
		WHEN current_sales - LAG(current_sales) OVER (PARTITION BY product_name ORDER BY order_year) > 0 THEN 'Increase'
		WHEN current_sales - LAG(current_sales) OVER (PARTITION BY product_name ORDER BY order_year) < 0 THEN 'Decrease'
		ELSE 'No change'
	END AS py_change
FROM yearly_product_sales

-- Part whole analysis
WITH category_sales AS(
SELECT
	p.category,
	SUM(f.sales_amount) AS total_sales_by_category
FROM gold.fact_sales f
LEFT JOIN gold.dim_products p
ON p.product_key = f.product_key
GROUP BY p.category
)

SELECT 
	category,
	total_sales_by_category,
	SUM(total_sales_by_category) OVER() AS overall_sales,
	CONCAT(ROUND(CAST(total_sales_by_category AS FLOAT ) / SUM(total_sales_by_category) OVER() * 100,2), '%') as precentage_of_total
FROM category_sales
ORDER BY total_sales_by_category desc

-- Data Segementation
WITH product_segments AS(
SELECT 
	product_key,
	product_name,
	cost,
	CASE 
		WHEN cost < 100 THEN 'below 100'
		WHEN cost BETWEEN 100 AND 500 THEN '100-500'
		WHEN cost BETWEEN 500 AND 1000 THEN '500-1000'
		ELSE 'Above 1000'
	END AS cost_range
FROM gold.dim_products
)

SELECT 
	cost_range,
	COUNT(product_key) AS total_products
FROM product_segments
GROUP BY cost_range
ORDER BY total_products DESC

-- gROUP CUSTOMERS INto 3 segments
WITH customer_spending AS(
SELECT
	c.customer_key,
	SUM(f.sales_amount) AS total_spending,
	MIN(order_date) as first_order,
	MAX(order_date) as last_order,
	DATEDIFF(MONTH,MIN(order_date),MAX(order_date)) as lifespan
FROM gold.fact_sales f
LEFT JOIN gold.dim_customer c
ON f.customer_key = c.customer_key
GROUP BY c.customer_key
)

SELECT
	customer_segment,
	COUNT(customer_key) as total_customers
FROM(
SELECT
	customer_key,
	CASE
		WHEN lifespan >= 12 AND total_spending > 5000 THEN 'VIP'
		WHEN lifespan >= 12 AND total_spending <= 5000 THEN 'Regular'
		ELSE 'New'
	END AS customer_segment
FROM customer_spending
)t
GROUP BY customer_segment
ORDER BY total_customers DESC
